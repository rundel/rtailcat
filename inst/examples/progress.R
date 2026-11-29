# Generated from vignettes/building-on-rtailcat.qmd by tools/vignette.R
# Edit the vignette, not this file

progress_record = function(monitor, datagram) {
  # Store reports with a job name and a positive integer sequence number

  event = tryCatch(
    datagram |> rawToChar() |> jsonlite::fromJSON(simplifyVector = FALSE),
    error = \(e) NULL
  )
  if (
    !is.list(event) ||
      is.null(names(event)) ||
      anyDuplicated(names(event)) ||
      any(!nzchar(names(event)))
  ) {
    return(invisible(monitor))
  }
  job = event[["job"]]
  seq = event[["seq"]]
  if (
    is.character(job) &&
      length(job) == 1L &&
      nzchar(job) &&
      is.numeric(seq) &&
      length(seq) == 1L &&
      is.finite(seq) &&
      seq >= 1 &&
      seq == floor(seq)
  ) {
    monitor$events[[length(monitor$events) + 1L]] = event
    monitor$last_seen[[job]] = Sys.time()
  }
  invisible(monitor)
}

progress_monitor = function(port = 9000L) {
  # Starts collecting progress reports in the background and returns the monitor

  srv = TailcatServer$new()
  lst = srv$listen(port, network = "udp")
  monitor = new.env(parent = emptyenv())
  monitor$server = srv
  monitor$listener = lst
  monitor$events = list()
  monitor$last_seen = list()

  # A failed flow is closed anyway and there is no one to tell, so its error is
  # dropped instead of becoming a warning
  lst$serve(\(conn) {
    conn$read_loop(
      \(datagram) progress_record(monitor, datagram),
      on_error = \(e) NULL
    )
  })
  address = tailcat_reveal(srv$address)
  cli::cli_inform(c(
    "Collecting progress reports on UDP port {port}. Address for the jobs:",
    "{address}"
  ))
  structure(monitor, class = "progress_monitor")
}

progress_data = function(monitor) {
  # Returns the reports as a tibble with one row per report, ordered by job and sequence number

  events = monitor$events
  if (length(events) == 0) {
    return(tibble::tibble(job = character(), seq = integer()))
  }

  # Keep arrays and objects in list-columns so each report contributes one row.
  cols = events |> lapply(names) |> unlist() |> unique()
  columns = lapply(cols, function(name) {
    values = lapply(events, \(event) event[[name]])
    scalar = vapply(
      values,
      \(x) is.null(x) || (is.atomic(x) && length(x) == 1L),
      logical(1)
    )
    if (all(scalar)) {
      return(unlist(
        lapply(values, \(x) if (is.null(x)) NA else x),
        use.names = FALSE
      ))
    }
    values
  })
  out = tibble::as_tibble(stats::setNames(columns, cols))
  out[order(out$job, out$seq), ]
}

progress_stop = function(monitor) {
  # Stops collecting reports, closes the monitor's server, and returns the monitor

  monitor$server$close()
  invisible(monitor)
}

print.progress_monitor = function(x, ...) {
  # Shows how many reports have arrived from how many jobs, and whether more can arrive

  n = length(x$events)
  jobs = length(x$last_seen)
  state = if (x$listener$is_serving) "collecting" else "stopped"
  "<progress monitor> {n} report{?s} from {jobs} job{?s} ({state})" |>
    cli::pluralize() |>
    cat("\n", sep = "")
  invisible(x)
}

progress_reporter = function(address, job, port = 9000L) {
  # Connects a job to a monitor and returns a reporter for progress_report()

  if (!is.character(job) || length(job) != 1L || is.na(job) || !nzchar(job)) {
    cli::cli_abort("{.arg job} must be a nonempty string.")
  }
  cl = TailcatClient$new(address)
  reporter = new.env(parent = emptyenv())
  reporter$client = cl
  reporter$conn = cl$dial(port, network = "udp", timeout = 60)
  reporter$job = job
  reporter$seq = 0L
  reporter$unsent = 0L
  reporter
}

progress_report = function(.reporter, ...) {
  # Sends one report with the fields in `...` and returns the reporter

  fields = list(...)
  field_names = names(fields)
  if (
    length(field_names) != length(fields) || any(!nzchar(field_names)) || anyDuplicated(field_names)
  ) {
    cli::cli_abort("Give each report field a unique, nonempty name.")
  }
  reserved = intersect(field_names, c("job", "seq"))
  if (length(reserved) > 0) {
    cli::cli_abort(
      "A report cannot have {cli::qty(reserved)}field{?s} named {.field {reserved}}."
    )
  }
  seq = .reporter$seq + 1L
  .reporter$seq = seq
  payload = c(list(job = .reporter$job, seq = seq), fields) |>
    jsonlite::toJSON(auto_unbox = TRUE, digits = NA) |>
    charToRaw()
  limit = tailcat_udp_max_payload()
  if (length(payload) > limit) {
    cli::cli_warn(c(
      "Report {seq} was not sent.",
      "i" = "It is {length(payload)} bytes; a datagram holds at most {limit}."
    ))
    .reporter$unsent = .reporter$unsent + 1L
    return(invisible(.reporter))
  }

  # Monitoring must never slow down or stop the job, so a failed send is
  # given up after a second and only counted
  tryCatch(
    .reporter$conn$write(payload, timeout = 1),
    error = \(e) {
      .reporter$unsent = .reporter$unsent + 1L
    }
  )
  invisible(.reporter)
}

progress_done = function(reporter) {
  # Disconnects the reporter from the monitor and returns the reporter

  reporter$client$close()
  invisible(reporter)
}

progress_app = function(monitor, x = "iter", y = "loss") {
  # A Shiny app plotting `y` against `x` for each job, with their latest reports

  ui = shiny::fluidPage(
    shiny::titlePanel("Job progress"),
    shiny::plotOutput("plot"),
    shiny::tableOutput("latest")
  )
  server = function(input, output, session) {
    # Polling is enough: the monitor collects reports on its own
    data = shiny::reactivePoll(
      1000,
      session,
      checkFunc = \() length(monitor$events),
      valueFunc = \() progress_data(monitor)
    )
    output$plot = shiny::renderPlot({
      d = data()
      shiny::req(nrow(d) > 0, x %in% names(d), y %in% names(d))
      jobs = unique(d$job)
      graphics::plot(d[[x]], d[[y]], type = "n", xlab = x, ylab = y)
      for (i in seq_along(jobs)) {
        rows = d$job == jobs[i]
        graphics::lines(d[[x]][rows], d[[y]][rows], col = i, lwd = 2)
      }
      graphics::legend(
        "topright",
        legend = jobs,
        col = seq_along(jobs),
        lwd = 2,
        bty = "n"
      )
    })
    output$latest = shiny::renderTable({
      d = data()
      shiny::req(nrow(d) > 0)
      latest = d[!duplicated(d$job, fromLast = TRUE), ]
      seen = do.call(c, monitor$last_seen[latest$job])
      latest$age = difftime(Sys.time(), seen, units = "secs") |>
        as.double() |>
        round() |>
        paste("s")
      latest
    })
  }
  shiny::shinyApp(ui, server)
}
