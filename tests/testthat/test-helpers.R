test_that("keys round-trip through an owner-only JSON file", {
  dir = withr::local_tempdir()
  path = file.path(dir, "sub", "keys.json")
  keys = tailcat_keygen()
  expect_identical(expect_invisible(tailcat_keys_save(keys, path)), keys)
  loaded = tailcat_keys_load(path)
  expect_s3_class(loaded, "tailcat_keys")
  expect_s3_class(loaded$private_key, "tailcat_secret")
  expect_s3_class(loaded$preshared_key, "tailcat_secret")
  expect_identical(unclass(loaded), unclass(keys))
  json = jsonlite::fromJSON(path)
  expect_identical(sort(names(json)), c("preshared_key", "private_key", "public_key"))
  expect_identical(json$private_key, tailcat_reveal(keys$private_key))
  expect_identical(list.files(dirname(path), all.files = TRUE, no.. = TRUE), "keys.json")

  expect_error(tailcat_keys_save(keys, path), "already exists", class = "tailcat_invalid_argument")
  other = tailcat_keygen()
  tailcat_keys_save(other, path, overwrite = TRUE)
  expect_identical(tailcat_keys_load(path)$public_key, other$public_key)

  skip_on_os("windows")
  expect_identical(as.character(file.mode(path)), "600")
  expect_identical(as.character(file.mode(dirname(path))), "700")
  Sys.chmod(path, "644")
  expect_warning(tailcat_keys_load(path), "can be read by other users", class = "tailcat_warning")
})

test_that("tailcat_keygen(path) creates the keys once and then loads them", {
  path = file.path(withr::local_tempdir(), "keys.json")
  keys = tailcat_keygen(path)
  expect_true(file.exists(path))
  expect_identical(unclass(tailcat_keygen(path)), unclass(keys))
  expect_false(identical(tailcat_keygen()$public_key, keys$public_key))
})

test_that("saving and loading keys check their input", {
  dir = withr::local_tempdir()
  expect_error(
    tailcat_keys_save(list(), file.path(dir, "k")),
    "tailcat_keys",
    class = "tailcat_invalid_argument"
  )
  expect_error(tailcat_keys_save(tailcat_keygen(), NA), "path", class = "tailcat_invalid_argument")
  expect_error(
    tailcat_keys_save(tailcat_keygen(), file.path(dir, "k"), overwrite = NA),
    "overwrite",
    class = "tailcat_invalid_argument"
  )
  expect_error(
    tailcat_keys_load(file.path(dir, "missing")),
    "does not exist",
    class = "tailcat_invalid_argument"
  )
  bad = file.path(dir, "bad.json")
  writeLines('{"private_key": "x"}', bad)
  Sys.chmod(bad, "600")
  expect_error(
    tailcat_keys_load(bad),
    "not a tailcat keys file",
    class = "tailcat_invalid_argument"
  )
  writeLines("not json", bad)
  expect_error(
    tailcat_keys_load(bad),
    "not a tailcat keys file",
    class = "tailcat_invalid_argument"
  )
})

test_that("an address round-trips through an owner-only file", {
  address = gsub("\n", "", tc_address(list(p = as.raw(1:32), k = as.raw(33:64), i = 10)))
  path = file.path(withr::local_tempdir(), "address")
  secret = new_secret(address)
  expect_identical(expect_invisible(tailcat_address_write(secret, path)), secret)
  expect_identical(readLines(path), address)
  read = tailcat_address_read(path)
  expect_s3_class(read, "tailcat_secret")
  expect_identical(tailcat_reveal(read), address)
  expect_error(
    tailcat_address_write(address, path),
    "already exists",
    class = "tailcat_invalid_argument"
  )
  tailcat_address_write(address, path, overwrite = TRUE)

  writeLines(c("", paste0("  ", address, "  "), ""), path)
  expect_identical(tailcat_reveal(suppressWarnings(tailcat_address_read(path))), address)
  writeLines("tcnotanaddress", path)
  expect_error(
    suppressWarnings(tailcat_address_read(path)),
    "valid tailcat address",
    class = "tailcat_invalid_argument"
  )
  writeLines(c(address, address), path)
  expect_error(
    suppressWarnings(tailcat_address_read(path)),
    "exactly one address",
    class = "tailcat_invalid_argument"
  )
  expect_error(
    tailcat_address_write(NA_character_, path),
    "address",
    class = "tailcat_invalid_argument"
  )

  skip_on_os("windows")
  tailcat_address_write(address, path, overwrite = TRUE)
  expect_identical(as.character(file.mode(path)), "600")
  Sys.chmod(path, "640")
  expect_warning(
    tailcat_address_read(path),
    "can be read by other users",
    class = "tailcat_warning"
  )
})

test_that("tailcat_address_write() takes a started server", {
  skip_relay()
  srv = relay_server()
  srv$start()
  path = file.path(withr::local_tempdir(), "address")
  expect_identical(tailcat_address_write(srv, path), srv)
  expect_identical(tailcat_reveal(tailcat_address_read(path)), tailcat_reveal(srv$address))
  unstarted = relay_server()
  expect_error(tailcat_address_write(unstarted, file.path(dirname(path), "other")), "not started")
})

test_that("tailcat_reveal() strips the secret class and nothing else", {
  secret = new_secret(c("a", "b"))
  expect_identical(tailcat_reveal(secret), c("a", "b"))
  expect_identical(tailcat_reveal("plain"), "plain")
  expect_error(tailcat_reveal(1), "tailcat_secret", class = "tailcat_invalid_argument")
})

test_that("tailcat_udp_max_payload() gives the datagram limit", {
  expect_identical(tailcat_udp_max_payload(), 1232L)
})

test_that("tailcat_wait() returns a promise's value or signals its rejection", {
  p = promises::promise(\(resolve, reject) later::later(\() resolve(42), 0.1))
  expect_identical(tailcat_wait(p, timeout = 5), 42)
  expect_identical(tailcat_wait(promises::promise_resolve("now"), timeout = 0), "now")

  p = promises::promise(\(resolve, reject) later::later(\() reject(simpleError("nope")), 0.1))
  expect_error(tailcat_wait(p, timeout = 5), "nope")
  expect_error(tailcat_wait(promises::promise_reject("plain"), timeout = 5), "plain")

  never = promises::promise(\(resolve, reject) NULL)
  cond = tryCatch(tailcat_wait(never, timeout = 0.2), error = identity)
  expect_s3_class(cond, "tailcat_timeout")
  expect_match(
    conditionMessage(cond),
    "Timed out after 0.2 seconds trying to wait for the promise.",
    fixed = TRUE
  )
  expect_error(tailcat_wait(never, timeout = 0), class = "tailcat_timeout")

  expect_error(tailcat_wait(1), "promise", class = "tailcat_invalid_argument")
  expect_error(tailcat_wait(never, timeout = -1), "timeout", class = "tailcat_invalid_argument")
})

test_that("tailcat_run() runs the event loop until a condition holds or the timeout runs out", {
  state = new.env()
  state$n = 0
  later::later(\() state$n = 1, 0.1)
  expect_true(tailcat_run(\() state$n == 1, timeout = 5))
  expect_identical(state$n, 1)

  start = Sys.time()
  expect_false(tailcat_run(timeout = 0.3))
  expect_gte(as.double(Sys.time() - start, units = "secs"), 0.25)
  expect_false(tailcat_run(\() NA, timeout = 0))
  expect_invisible(tailcat_run(\() TRUE))

  expect_error(tailcat_run(1), "until", class = "tailcat_invalid_argument")
})

test_that("invalid relay options are reported as options", {
  withr::local_options(rtailcat.region = 1)
  expect_error(TailcatServer$new(), "rtailcat.region", class = "tailcat_invalid_argument")
  withr::local_options(rtailcat.region = "{not json")
  expect_error(
    TailcatServer$new(),
    "rtailcat.region.*not valid JSON",
    class = "tailcat_invalid_argument"
  )
  withr::local_options(rtailcat.region = NULL, rtailcat.relay_map_url = c("a", "b"))
  address = tc_address(list(p = as.raw(1:32), k = as.raw(33:64), i = 10))
  expect_error(
    TailcatClient$new(address),
    "rtailcat.relay_map_url",
    class = "tailcat_invalid_argument"
  )
  expect_error(TailcatServer$new(), "rtailcat.relay_map_url", class = "tailcat_invalid_argument")
  expect_error(
    tailcat_address_resolve(address),
    "rtailcat.relay_map_url",
    class = "tailcat_invalid_argument"
  )
  cl = TailcatClient$new(address, relay_map_url = "https://example.invalid/map.json")
  expect_false(cl$is_closed)
  cl$close()
})

test_that("the relay options configure servers and clients created without relay arguments", {
  skip_relay()
  skip_if(is.null(relay_region()), "the public relays need no options")
  withr::local_options(
    rtailcat.region = relay_region(),
    rtailcat.relay_map_url = relay_map_url()
  )
  srv = TailcatServer$new()
  on.exit(srv$close(), add = TRUE)
  lst = srv$listen(0)
  expect_identical(
    tailcat_address_parse(srv$address)$regions[[1]]$nodes[[1]]$host_name,
    "127.0.0.1"
  )
  cl = TailcatClient$new(srv$address)
  on.exit(cl$close(), add = TRUE)
  pair = connect_pair(lst, cl, lst$port)
  pair$client$write_message("via options")
  expect_identical(pair$server$read_message(timeout = 20, as = "text"), "via options")
})

test_that("close(drain = ) drains before closing and is harmless when repeated", {
  skip_relay()
  srv = relay_server()
  lst = srv$listen(0)
  cl = relay_client(srv$address)
  pair = connect_pair(lst, cl, lst$port)
  pair$client$write("bye")
  pair$client$close_write()
  expect_identical(pair$server$read_all(timeout = 20, as = "text"), "bye")
  pair$server$close_write()
  pair$server$close()
  pair$client$close()
  expect_identical(cl$close(drain = 2), cl)
  expect_true(cl$is_closed)
  expect_identical(cl$close(drain = 2), cl)
  expect_identical(srv$close(drain = 2), srv)
  expect_true(srv$is_closed)
  expect_identical(srv$close(drain = 2), srv)

  unstarted = relay_server()
  expect_identical(unstarted$close(drain = 1), unstarted)
  expect_true(unstarted$is_closed)

  other = relay_server()
  expect_error(other$close(drain = -1), "drain", class = "tailcat_invalid_argument")
  expect_false(other$is_closed)
})

test_that("concurrent key generation returns the published identity to both callers", {
  skip_if_not_installed("processx")
  dir = withr::local_tempdir()
  path = file.path(dir, "new", "keys.json")
  start = file.path(dir, "start")
  code = c(
    'cat("ready\n")',
    paste0("while (!file.exists(", deparse(start), ")) Sys.sleep(0.01)"),
    paste0("cat(tailcat_keygen(", deparse(path), ")$public_key)")
  )
  workers = lapply(1:2, \(i) child_r(code))
  withr::defer(lapply(workers, \(p) p$kill()))
  for (p in workers) {
    expect_true("ready" %in% wait_child_line(p, "^ready$"))
  }
  file.create(start)
  keys = lapply(workers, \(p) child_finish(p)$stdout)
  expect_identical(keys, rep(list(tailcat_keys_load(path)$public_key), 2))
})

test_that("publishing a completed secret file refuses an occupied destination", {
  dir = withr::local_tempdir()
  target = file.path(dir, "keys.json")
  first = file.path(dir, "first.tmp")
  second = file.path(dir, "second.tmp")
  writeLines("first", first)
  writeLines("second", second)
  expect_true(publish_file(first, target))
  expect_false(publish_file(second, target))
  expect_identical(readLines(target), "first")
})
