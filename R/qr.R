#' Show a tailcat address as a QR code
#'
#' @description
#' `tailcat_address_qr()` encodes a server's address as a QR code, for copying it off a screen that cannot be pasted from, such as a remote console, or onto a phone. Scanning the code gives the address as text; nothing is opened. It is the counterpart of `tailcat serve --qr` in the tailcat command line tool, which the library does not provide, so the code is built in R with the 'qrcode' package (which must be installed) at the same error correction level (M).
#'
#' The address is a secret, and the QR code is the address in another form: anyone who can scan it, or see a screenshot of it, can connect to the server. Show it only where that is intended.
#'
#' @details
#' Printing the result shows the code. With `output = "auto"` it is drawn as a plot in RStudio and Positron, whose plot panes show it at a size that scans well, and in documents rendered with knitr or Quarto, and as text everywhere else, such as R in a terminal or `Rscript`. `"plot"` and `"text"` choose one regardless of where R runs.
#'
#' As text, the code is drawn with Unicode half-block characters, two rows of modules per line, as `tailcat serve --qr` does, or with `#` characters, two per module, when the console cannot show UTF-8, with a quiet zone four modules wide around it. When the console shows colors (see [cli::num_ansi_colors()]), the code sets its own black on white, so it looks the same in light and dark themes; with 256 colors or more they come from the fixed part of the palette, which themes do not change, while with 8 or 16 they are the theme's black and white. Without UTF-8, colors draw each module as two spaces with a black or white background instead of `#` characters, so the modules are solid. Without colors, as when output goes to a file, the light modules and the quiet zone are drawn as blocks in the text color, so the code reads correctly on a dark background and in reverse on a light one, which most phone cameras also scan. In a console with neither UTF-8 nor colors the `#` characters make a weak code that may not scan; use `plot()`, or force colors with `options(cli.num_colors = 256)`. A line of the code must fit on one console line, so printing as text raises an error (class `tailcat_failure`) when the console is narrower than the code, as reported by [cli::console_width()]; widen the console, or use `plot()`. `format()` returns the lines without checking the width.
#'
#' @param address A started [TailcatServer], or an address as a string or [tailcat_secret].
#' @param output How printing shows the code: `"auto"` (a plot in RStudio, Positron, and knitr, text otherwise), `"text"`, or `"plot"`. For `print()`, `NULL` uses the choice given to `tailcat_address_qr()`.
#' @param x A `tailcat_qr` object.
#' @param ... Ignored.
#' @return `tailcat_address_qr()` returns a `tailcat_qr` object: a logical matrix of the code's modules (`TRUE` is dark), without the quiet zone. `print()` and `plot()` return it invisibly; `format()` returns the text lines as a character vector.
#' @seealso [tailcat_reveal()] to show the address as text, [tailcat_address_write()] to pass it through a file.
#' @examples
#' \dontrun{
#' srv = TailcatServer$new()
#' srv$start()
#' tailcat_address_qr(srv)
#' print(tailcat_address_qr(srv), output = "text")
#' }
#' @export
tailcat_address_qr = function(address, output = c("auto", "text", "plot")) {
  text = if (is_tailcat_object(address, "TailcatServer")) address$address else address
  text = check_address(text)
  output = match_choice(output, qr_outputs, "output")
  rlang::check_installed("qrcode", "to draw a QR code.")
  rtc_value(rtc_address_parse(text), op = "parse the address", arg = "address")
  if (nchar(text, type = "bytes") > qr_max_bytes) {
    abort_invalid(c(
      "{.arg address} is too long to encode as a QR code.",
      i = "A QR code holds at most {qr_max_bytes} bytes; the address has {nchar(text, type = 'bytes')}."
    ))
  }
  new_qr(qrcode::qr_code(text, ecl = "M"), output)
}

qr_outputs = c("auto", "text", "plot")

# The byte-mode capacity of the largest QR code (version 40) at level M.
qr_max_bytes = 2331L

# The quiet zone the QR code specification asks for, in modules.
qr_quiet_zone = 4L

# Only the modules are kept: qrcode's object also holds the encoded string as
# an attribute, which would put the address in plain text into str() and dput().
# The matrix is cropped to the code itself, since qrcode adds a border of its
# own, and the finder patterns put dark modules in the first and last rows and
# columns.
new_qr = function(code, output) {
  modules = matrix(as.logical(code), nrow = nrow(code))
  rows = range(which(rowSums(modules) > 0))
  cols = range(which(colSums(modules) > 0))
  modules = modules[rows[[1]]:rows[[2]], cols[[1]]:cols[[2]], drop = FALSE]
  structure(modules, class = "tailcat_qr", output = output)
}

qr_with_quiet_zone = function(x) {
  modules = matrix(as.logical(unclass(x)), nrow = nrow(x))
  n = ncol(modules) + 2L * qr_quiet_zone
  padded = matrix(FALSE, nrow = nrow(modules) + 2L * qr_quiet_zone, ncol = n)
  inner = qr_quiet_zone + seq_len(nrow(modules))
  padded[inner, qr_quiet_zone + seq_len(ncol(modules))] = modules
  padded
}

# Console columns one line of the text rendering takes.
qr_text_width = function(x, utf8 = cli::is_utf8_output()) {
  (ncol(x) + 2L * qr_quiet_zone) * if (utf8) 1L else 2L
}

# Unlike ggplot2, which always draws on the current device (a PDF file under
# Rscript), text is the default outside a plot pane. RStudio's console and
# Positron's ark set .Platform$GUI; R in a terminal and Rscript do not. A
# knitr document gets a figure, as it does from a ggplot.
qr_auto_output = function() {
  in_ide = .Platform$GUI %in% c("RStudio", "Positron")
  if (in_ide || isTRUE(getOption("knitr.in.progress"))) "plot" else "text"
}

#' @rdname tailcat_address_qr
#' @export
format.tailcat_qr = function(x, ...) {
  qr_text(x, cli::is_utf8_output(), cli::num_ansi_colors() > 1L)
}

# Full, upper half, and lower half blocks, built from code points so that the
# source stays ASCII (R CMD check warns about non-ASCII R code).
qr_blocks = intToUtf8(c(0x2588, 0x2580, 0x2584), multiple = TRUE)

# Without colors the glyphs take the console's text color, so light modules
# are drawn: right way round on a dark background, reversed on a light one.
# With colors the code sets black on white itself and draws the dark modules,
# which is right in any theme. Exact colors keep a theme's palette from
# replacing them where the console has 256 colors or more. Without UTF-8 a #
# fills only part of its cell, so with colors the modules are background
# colored spaces instead, which are solid.
qr_text = function(x, utf8, colors) {
  modules = qr_with_quiet_zone(x)
  if (!colors) {
    return(if (utf8) qr_half_blocks(!modules) else qr_double_hashes(!modules))
  }
  if (!utf8) {
    return(qr_colored_spaces(modules))
  }
  style = cli::combine_ansi_styles(qr_black(), qr_white(bg = TRUE))
  as.character(style(qr_half_blocks(modules)))
}

qr_black = function(bg = FALSE) cli::make_ansi_style("#000000", bg = bg)

qr_white = function(bg = FALSE) cli::make_ansi_style("#FFFFFF", bg = bg)

qr_double_hashes = function(marked) {
  apply(marked, 1, \(row) paste(ifelse(row, "##", "  "), collapse = ""))
}

# One styled run per stretch of same-colored modules, two spaces per module.
qr_colored_spaces = function(modules) {
  dark = qr_black(bg = TRUE)
  light = qr_white(bg = TRUE)
  apply(modules, 1, \(row) {
    runs = rle(row)
    spaces = strrep("  ", runs$lengths)
    styled = ifelse(runs$values, dark(spaces), light(spaces))
    paste(styled, collapse = "")
  })
}

# Two rows of modules per line. The quiet zone is unmarked under colors and
# marked without them, so an odd last row is padded to match it.
qr_half_blocks = function(marked) {
  if (nrow(marked) %% 2L == 1L) {
    marked = rbind(marked, marked[1, ])
  }
  top = marked[c(TRUE, FALSE), , drop = FALSE]
  bottom = marked[c(FALSE, TRUE), , drop = FALSE]
  glyphs = matrix(" ", nrow = nrow(top), ncol = ncol(top))
  glyphs[top & bottom] = qr_blocks[[1]]
  glyphs[top & !bottom] = qr_blocks[[2]]
  glyphs[!top & bottom] = qr_blocks[[3]]
  apply(glyphs, 1, paste, collapse = "")
}

#' @rdname tailcat_address_qr
#' @export
print.tailcat_qr = function(x, output = NULL, ...) {
  output = if (is.null(output)) attr(x, "output") %||% "auto" else output
  output = match_choice(output, qr_outputs, "output")
  if (output == "auto") {
    output = qr_auto_output()
  }
  if (output == "plot") {
    return(plot(x))
  }
  utf8 = cli::is_utf8_output()
  needed = qr_text_width(x, utf8)
  width = cli::console_width()
  if (needed > width) {
    tailcat_abort(
      status_failure,
      headline = "The console is too narrow to show the QR code.",
      bullets = c(
        i = cli::format_inline("The code needs {needed} columns; the console has {width}."),
        i = cli::format_inline("Widen the console, or draw the code with {.code plot()}.")
      )
    )
  }
  cat(qr_text(x, utf8, cli::num_ansi_colors() > 1L), sep = "\n")
  invisible(x)
}

#' @rdname tailcat_address_qr
#' @export
plot.tailcat_qr = function(x, ...) {
  modules = qr_with_quiet_zone(x)
  n = ncol(modules)
  old = graphics::par(mar = rep(0, 4))
  on.exit(graphics::par(old))
  graphics::plot.new()
  graphics::plot.window(c(0, n), c(0, n), asp = 1, xaxs = "i", yaxs = "i")
  graphics::rasterImage(
    grDevices::as.raster(ifelse(modules, "black", "white")),
    0,
    0,
    n,
    n,
    interpolate = FALSE
  )
  invisible(x)
}
