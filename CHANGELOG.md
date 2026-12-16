# Changelog

## 0.0.1

- Added: The Tcl client of the content REST API `/api/content/v1`, generated from the kernel's core contract
  (OpenAPI 3.1, schema da5fb4df49c5): every schema and every operation as data, and a client method for every
  operation, with its arguments checked against the contract before anything is sent.
- Added: The package `exponentialcms` for Tcl 8.6 and 9 (TclOO), on the `http` package with `tls` for https
  (server name sent, certificate checked), synchronous or asynchronous with `-command`; JSON read by a decoder in
  plain Tcl that tells `null` apart from the string `"null"`.
- Added: Errors with the `-errorcode` `{EXPONENTIALCMS KIND status code info}` for `try ... trap`, with the RFC 9457
  problem details of the API and `Retry-After`; 304 to `-if_none_match` as `NOT_MODIFIED`; the headers of an answer
  (ETag, schema hash, cache tags, request id); `each_child` through the cursors.
- Added: `install.tcl` and the TEApot metadata `teapot.txt`.
- Added: CI validates the contract, checks that the generated client is current, runs the tcltest suite, the http
  transport against a stand-in server, https and the installed package on Tcl 8.6, 9.0 and 9.1; the Contract
  workflow regenerates the client from the kernel's current contract and opens a pull request; the Release workflow
  publishes a tag as a GitHub release with the package as `.tar.gz` and `.zip` and `SHA256SUMS`.
