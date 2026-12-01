qr_address = function() {
  gsub("\n", "", tc_address(list(p = as.raw(1:32), k = as.raw(33:64), q = as.raw(65:96), i = 10)))
}

test_that("tailcat_address_qr() keeps only the modules, never the address", {
  skip_if_not_installed("qrcode")
  address = qr_address()
  qr = tailcat_address_qr(new_secret(address))
  expect_s3_class(qr, "tailcat_qr")
  expect_true(is.logical(qr) && is.matrix(qr))
  expect_identical(nrow(qr), ncol(qr))
  expect_identical((ncol(qr) - 21L) %% 4L, 0L)
  expect_setequal(names(attributes(qr)), c("dim", "class", "output"))
  expect_true(all(qr[1:7, 1]) && all(qr[1, 1:7]))

  withr::local_options(cli.width = 400)
  shown = c(
    utils::capture.output(utils::str(qr)),
    deparse(qr),
    utils::capture.output(print(qr, output = "text"))
  )
  expect_false(any(grepl(address, shown, fixed = TRUE)))
})

test_that("text output uses half blocks, or two #s per module without UTF-8", {
  skip_if_not_installed("qrcode")
  qr = tailcat_address_qr(qr_address())
  n = ncol(qr) + 8L

  blocks = rtailcat:::qr_blocks
  utf8 = rtailcat:::qr_text(qr, utf8 = TRUE, colors = FALSE)
  expect_length(utf8, ceiling(n / 2))
  expect_true(all(nchar(utf8) == n))
  expect_identical(utf8[[1]], strrep(blocks[[1]], n))
  expect_true(all(strsplit(paste(utf8, collapse = ""), "")[[1]] %in% c(" ", blocks)))

  ascii = rtailcat:::qr_text(qr, utf8 = FALSE, colors = FALSE)
  expect_length(ascii, n)
  expect_true(all(nchar(ascii) == 2L * n))
  expect_identical(ascii[1:4], rep(strrep("#", 2L * n), 4))
  expect_identical(substring(ascii[[5]], 9, 22), strrep(" ", 14))
})

test_that("with colors the code is black on white and draws the dark modules", {
  skip_if_not_installed("qrcode")
  qr = tailcat_address_qr(qr_address())
  n = ncol(qr) + 8L
  blocks = rtailcat:::qr_blocks
  plain = rtailcat:::qr_text(qr, utf8 = TRUE, colors = FALSE)

  withr::local_options(cli.num_colors = 256L)
  colored = rtailcat:::qr_text(qr, utf8 = TRUE, colors = TRUE)
  expect_true(all(grepl("\033[38;5;232m", colored, fixed = TRUE)))
  expect_true(all(grepl("\033[48;5;255m", colored, fixed = TRUE)))
  stripped = cli::ansi_strip(colored)
  expect_identical(stripped[[1]], strrep(" ", n))
  swap = \(x) {
    chartr(
      paste0(" ", paste(blocks, collapse = "")),
      paste0(blocks[[1]], " ", blocks[[3]], blocks[[2]]),
      x
    )
  }
  expect_identical(stripped, swap(plain))

  withr::local_options(cli.num_colors = 16777216L)
  truecolor = rtailcat:::qr_text(qr, utf8 = FALSE, colors = TRUE)
  expect_identical(cli::ansi_strip(truecolor), rep(strrep(" ", 2L * n), n))
  runs = regmatches(truecolor, gregexpr("\033\\[48;2;[0-9;]+m +", truecolor))
  decoded = t(vapply(
    runs,
    \(line) {
      dark = grepl("48;2;0;0;0m", line, fixed = TRUE)
      width = nchar(sub("^.*m", "", line)) / 2L
      rep(dark, width)
    },
    logical(n)
  ))
  expect_identical(decoded, rtailcat:::qr_with_quiet_zone(qr))

  withr::local_options(cli.num_colors = 256L, cli.unicode = TRUE, cli.width = n)
  expect_identical(utils::capture.output(print(qr, output = "text")), colored)
  expect_identical(format(qr), colored)
})

test_that("printing as text checks the console width", {
  skip_if_not_installed("qrcode")
  qr = tailcat_address_qr(qr_address(), output = "text")
  n = ncol(qr) + 8L

  withr::local_options(cli.unicode = TRUE, cli.width = n)
  out = utils::capture.output(expect_invisible(print(qr)))
  expect_identical(out, format(qr))

  withr::local_options(cli.width = n - 1L)
  cnd = expect_error(print(qr), "too narrow", class = "tailcat_failure")
  expect_match(conditionMessage(cnd), paste0("needs ", n, " columns"), fixed = TRUE)
  expect_match(conditionMessage(cnd), paste0("has ", n - 1L), fixed = TRUE)

  withr::local_options(cli.unicode = FALSE, cli.width = 2L * n - 1L)
  expect_error(print(qr), "too narrow", class = "tailcat_failure")
  withr::local_options(cli.width = 2L * n)
  expect_length(utils::capture.output(print(qr)), n)
})

test_that("printing picks a plot or text, and plot() draws without checking the width", {
  skip_if_not_installed("qrcode")
  withr::local_pdf(withr::local_tempfile(fileext = ".pdf"))
  withr::local_options(cli.width = 10)
  qr = tailcat_address_qr(qr_address())
  expect_identical(attr(qr, "output"), "auto")
  expect_identical(utils::capture.output(expect_invisible(plot(qr))), character())
  expect_identical(utils::capture.output(print(qr, output = "plot")), character())
  expect_error(print(qr, output = "text"), class = "tailcat_failure")
  expect_error(print(qr, output = "Plot"), "must be one of", class = "tailcat_invalid_argument")

  local_mocked_bindings(qr_auto_output = \() "plot")
  expect_identical(utils::capture.output(print(qr)), character())
  local_mocked_bindings(qr_auto_output = \() "text")
  expect_error(print(qr), class = "tailcat_failure")
  expect_identical(
    utils::capture.output(print(tailcat_address_qr(qr_address(), output = "plot"))),
    character()
  )
})

test_that("the automatic choice plots in IDEs and knitr, and prints text elsewhere", {
  withr::local_options(knitr.in.progress = TRUE)
  expect_identical(rtailcat:::qr_auto_output(), "plot")
  withr::local_options(knitr.in.progress = NULL)
  expected = if (.Platform$GUI %in% c("RStudio", "Positron")) "plot" else "text"
  expect_identical(rtailcat:::qr_auto_output(), expected)
})

test_that("tailcat_address_qr() validates its arguments", {
  skip_if_not_installed("qrcode")
  expect_error(tailcat_address_qr(NA_character_), class = "tailcat_invalid_argument")
  expect_error(tailcat_address_qr("tcnotanaddress"), class = "tailcat_invalid_argument")
  expect_error(
    tailcat_address_qr(qr_address(), output = "pdf"),
    "must be one of",
    class = "tailcat_invalid_argument"
  )
  long = gsub(
    "\n",
    "",
    tc_address(list(
      p = as.raw(1:32),
      k = as.raw(33:64),
      r = list(list(i = 7, c = "sea", N = list(list(n = "7a", h = strrep("a", 2400)))))
    ))
  )
  expect_error(tailcat_address_qr(long), "too long", class = "tailcat_invalid_argument")
})
