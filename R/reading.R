# Native stream reads keep their place in the connection's read queue until
# completion. Protocol failures carry the counts used in the R condition.
stream_value = function(result, call) {
  if (!inherits(result, "rtc_read_problem")) {
    return(result)
  }
  headline = switch(
    result$problem,
    stream_limit = too_long_headline(result$limit),
    message_limit = paste0(
      "The message is ",
      format_count(result$expected),
      " bytes, more than `max_bytes` (",
      format_count(min(result$limit, .Machine$integer.max)),
      ")."
    ),
    short_header = "The stream ended in the middle of a message header.",
    short_body = paste0(
      "The stream ended after ",
      format_count(result$bytes - 4),
      " of the message's ",
      format_count(result$expected),
      " bytes."
    ),
    short_exact = paste0(
      "The stream ended after ",
      format_count(result$bytes),
      " of ",
      format_count(result$expected),
      " bytes."
    )
  )
  bullets = switch(
    result$problem,
    stream_limit = too_long_bullets,
    message_limit = c(
      i = "Only the message's length was read; the rest of the stream is the unread message, so close the connection."
    ),
    c(i = "The bytes read were discarded.")
  )
  tailcat_abort(
    status_failure,
    headline = headline,
    bytes = result$bytes,
    bullets = bullets,
    call = call
  )
}

encode_length = function(n) {
  as.raw(c(n %/% 2^24, (n %/% 2^16) %% 256, (n %/% 2^8) %% 256, n %% 256))
}

format_count = function(n) {
  format(n, scientific = FALSE, big.mark = ",")
}
