# Changelog

## rtailcat 0.0.0.9000

Initial version, embedding tailcat’s Go library through its C ABI
(version 1).

### Features

- R6 classes for both ends of a tailcat connection: `TailcatServer`
  (registers with a relay and publishes a secret address),
  `TailcatListener` (accepts TCP connections or UDP flows on a port),
  `TailcatClient` (dials a server by its address), and
  `TailcatConnection` (reads, writes, half-close, and connection info).
- Every blocking method has an `_async()` twin that returns a promise
  settled on the later event loop current at the call, and
  `TailcatListener$serve()` runs an accept loop that hands each
  connection to a handler. Pending asynchronous operations can be
  canceled with
  [`tailcat_cancel()`](https://rundel.github.io/rtailcat/reference/tailcat_cancel.md),
  and blocking calls can be interrupted without losing data that has
  already arrived.
- Reads and writes on one connection run in the order they were started,
  while a read and a write can run at the same time. `$read_all()` and
  `$read_all_async()` read to the end of a TCP stream, optionally
  limited by `max_bytes`.
- Errors are conditions of class `tailcat_error` with one subclass per C
  ABI status (`tailcat_invalid_argument`, `tailcat_closed`,
  `tailcat_timeout`, `tailcat_canceled`, `tailcat_failure`), carrying
  the `status` and the `bytes` transferred.
- Addresses, private keys, and pre-shared keys are `tailcat_secret`
  strings that print and format as `<redacted>`;
  [`format()`](https://rdrr.io/r/base/format.html) and
  [`print()`](https://rdrr.io/r/base/print.html) of the R6 objects never
  show them.
  [`tailcat_keygen()`](https://rundel.github.io/rtailcat/reference/tailcat_keygen.md)
  creates keys for a stable server address or client identity,
  `allowed_clients` and `$allow_client()` restrict who may connect, and
  [`tailcat_address_parse()`](https://rundel.github.io/rtailcat/reference/tailcat_address_parse.md),
  [`tailcat_address_resolve()`](https://rundel.github.io/rtailcat/reference/tailcat_address_resolve.md),
  and
  [`tailcat_build_info()`](https://rundel.github.io/rtailcat/reference/tailcat_build_info.md)
  inspect addresses and the embedded library.
- The option `rtailcat.max_operations` (default 1024) caps the number of
  operations in flight, each of which holds an operating system thread.
- Helpers for building protocols on top of a connection:
  `$write_message()` and `$read_message()` send and receive
  length-prefixed messages over TCP (a 4-byte big-endian length, then
  the bytes), with `max_bytes` checked before a message is read;
  `$read_exact()` reads exactly `n` bytes; `$read_loop()` and
  `$stop_reading()` read chunks, datagrams, or messages continuously on
  the event loop, like `$serve()` does for accepts. Each has an
  `_async()` twin where it blocks.
- [`tailcat_keys_save()`](https://rundel.github.io/rtailcat/reference/tailcat_keys_save.md),
  [`tailcat_keys_load()`](https://rundel.github.io/rtailcat/reference/tailcat_keys_save.md),
  and `tailcat_keygen(path)` keep keys in a JSON file that only the
  owner can read, and
  [`tailcat_address_write()`](https://rundel.github.io/rtailcat/reference/tailcat_address_write.md)
  and
  [`tailcat_address_read()`](https://rundel.github.io/rtailcat/reference/tailcat_address_write.md)
  do the same for an address.
  [`tailcat_reveal()`](https://rundel.github.io/rtailcat/reference/tailcat_reveal.md)
  returns the plain string of a `tailcat_secret` where an application
  means to show it.
- `$close(drain = )` on servers and clients waits for TCP shutdown
  traffic before closing.
- Methods and functions that change an object return it invisibly, so
  calls chain: `conn$write(data)$close_write()$read_all()`. This
  includes `$write()` and `$write_message()`, which return the
  connection rather than a byte count (their `_async()` twins resolve
  with it), and
  [`tailcat_keys_save()`](https://rundel.github.io/rtailcat/reference/tailcat_keys_save.md)
  and
  [`tailcat_address_write()`](https://rundel.github.io/rtailcat/reference/tailcat_address_write.md),
  which return their first argument.
- `TailcatListener$is_serving` and `TailcatConnection$is_reading` tell
  whether a `$serve()` or `$read_loop()` loop is running, and
  `TailcatConnection$is_readable()` whether a TCP read would return at
  once.
- `allowed_clients` and `$allow_client()` take `tailcat_keys` objects as
  well as public key strings.
- Subsetting a `tailcat_secret` with `[` or `[[`, and combining with
  [`c()`](https://rdrr.io/r/base/c.html), keep it a secret.
  [`tailcat_build_info()`](https://rundel.github.io/rtailcat/reference/tailcat_build_info.md)
  prints as a short summary.
- [`tailcat_wait()`](https://rundel.github.io/rtailcat/reference/tailcat_wait.md)
  and
  [`tailcat_run()`](https://rundel.github.io/rtailcat/reference/tailcat_wait.md)
  run the later event loop from a script, until a promise settles or a
  condition holds.
- The options `rtailcat.region` and `rtailcat.relay_map_url` set the
  relay for servers and clients created without those arguments.
- [`tailcat_udp_max_payload()`](https://rundel.github.io/rtailcat/reference/tailcat_udp_max_payload.md)
  gives the largest UDP datagram (1232 bytes).
- [`tailcat_address_qr()`](https://rundel.github.io/rtailcat/reference/tailcat_address_qr.md)
  shows a server’s address as a QR code, like `tailcat serve --qr`
  (which the library does not provide): as a plot in RStudio, Positron,
  and knitr, and as text in a terminal, with an error when the console
  is too narrow for it. It needs the ‘qrcode’ package.

### Departures from the C ABI

- `timeout = 0` is a non-blocking poll (data already received, a
  connection already waiting) rather than an already expired deadline.
- `TailcatClient$ping()` returns seconds rather than milliseconds, like
  `$disco_ping()` and the timeouts.
- `TailcatClient$disco_ping()` reports a ping that went through a relay
  as `direct = FALSE` with `endpoint = NA`, rather than as an empty
  `endpoint`.
- Field names in the results of `$info()`, `$disco_ping()`, and
  [`tailcat_address_parse()`](https://rundel.github.io/rtailcat/reference/tailcat_address_parse.md)
  are snake_case (`relay_port`, `relay_region_id`, and so on) instead of
  tailcat’s JSON names, and the relay map argument and option are
  `relay_map_url` and `rtailcat.relay_map_url` rather than
  `derp_map_url`; `tailcat_build_info()$raw` keeps Go’s own names.
