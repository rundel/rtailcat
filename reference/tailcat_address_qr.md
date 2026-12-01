# Show a tailcat address as a QR code

`tailcat_address_qr()` encodes a server's address as a QR code, for
copying it off a screen that cannot be pasted from, such as a remote
console, or onto a phone. Scanning the code gives the address as text;
nothing is opened. It is the counterpart of `tailcat serve --qr` in the
tailcat command line tool, which the library does not provide, so the
code is built in R with the 'qrcode' package (which must be installed)
at the same error correction level (M).

The address is a secret, and the QR code is the address in another form:
anyone who can scan it, or see a screenshot of it, can connect to the
server. Show it only where that is intended.

## Usage

``` r
tailcat_address_qr(address, output = c("auto", "text", "plot"))

# S3 method for class 'tailcat_qr'
format(x, ...)

# S3 method for class 'tailcat_qr'
print(x, output = NULL, ...)

# S3 method for class 'tailcat_qr'
plot(x, ...)
```

## Arguments

- address:

  A started
  [TailcatServer](https://rundel.github.io/rtailcat/reference/TailcatServer.md),
  or an address as a string or
  [tailcat_secret](https://rundel.github.io/rtailcat/reference/tailcat_secret.md).

- output:

  How printing shows the code: `"auto"` (a plot in RStudio, Positron,
  and knitr, text otherwise), `"text"`, or `"plot"`. For
  [`print()`](https://rdrr.io/r/base/print.html), `NULL` uses the choice
  given to `tailcat_address_qr()`.

- x:

  A `tailcat_qr` object.

- ...:

  Ignored.

## Value

`tailcat_address_qr()` returns a `tailcat_qr` object: a logical matrix
of the code's modules (`TRUE` is dark), without the quiet zone.
[`print()`](https://rdrr.io/r/base/print.html) and
[`plot()`](https://rdrr.io/r/graphics/plot.default.html) return it
invisibly; [`format()`](https://rdrr.io/r/base/format.html) returns the
text lines as a character vector.

## Details

Printing the result shows the code. With `output = "auto"` it is drawn
as a plot in RStudio and Positron, whose plot panes show it at a size
that scans well, and in documents rendered with knitr or Quarto, and as
text everywhere else, such as R in a terminal or `Rscript`. `"plot"` and
`"text"` choose one regardless of where R runs.

As text, the code is drawn with Unicode half-block characters, two rows
of modules per line, as `tailcat serve --qr` does, or with `#`
characters, two per module, when the console cannot show UTF-8, with a
quiet zone four modules wide around it. When the console shows colors
(see
[`cli::num_ansi_colors()`](https://cli.r-lib.org/reference/num_ansi_colors.html)),
the code sets its own black on white, so it looks the same in light and
dark themes; with 256 colors or more they come from the fixed part of
the palette, which themes do not change, while with 8 or 16 they are the
theme's black and white. Without UTF-8, colors draw each module as two
spaces with a black or white background instead of `#` characters, so
the modules are solid. Without colors, as when output goes to a file,
the light modules and the quiet zone are drawn as blocks in the text
color, so the code reads correctly on a dark background and in reverse
on a light one, which most phone cameras also scan. In a console with
neither UTF-8 nor colors the `#` characters make a weak code that may
not scan; use [`plot()`](https://rdrr.io/r/graphics/plot.default.html),
or force colors with `options(cli.num_colors = 256)`. A line of the code
must fit on one console line, so printing as text raises an error (class
`tailcat_failure`) when the console is narrower than the code, as
reported by
[`cli::console_width()`](https://cli.r-lib.org/reference/console_width.html);
widen the console, or use
[`plot()`](https://rdrr.io/r/graphics/plot.default.html).
[`format()`](https://rdrr.io/r/base/format.html) returns the lines
without checking the width.

## See also

[`tailcat_reveal()`](https://rundel.github.io/rtailcat/reference/tailcat_reveal.md)
to show the address as text,
[`tailcat_address_write()`](https://rundel.github.io/rtailcat/reference/tailcat_address_write.md)
to pass it through a file.

## Examples

``` r
if (FALSE) { # \dontrun{
srv = TailcatServer$new()
srv$start()
tailcat_address_qr(srv)
print(tailcat_address_qr(srv), output = "text")
} # }
```
