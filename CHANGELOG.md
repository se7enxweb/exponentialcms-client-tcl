# Changelog

## 0.0.2

- Updated: The client is generated from the kernel's core contract `share/api/exponential-core.openapi.json`
  (schema `32822b8b68a6`, published by se7enxweb/exponential since `d867300022`, before `da5fb4df49c5`), the read API with the editorial, media and access feature sets. The scripts take
  `CONTRACT=core|extended` (default core).
- Added: The operations of the editorial, media and access feature sets: drafts, versions, diff, locks, locations,
  translations, approval, scheduling, preview tokens, uploads, image aliases and focal points, access checks.
- Updated: `GET /resolve` takes `urlAlias`; `path` is deprecated and still accepted.
- Updated: `Content` is one object schema instead of an `allOf`, every cacheable GET takes `If-None-Match`, and eztags
  fields carry `<field>_tags`.
- Added: Every operation of the contract is a method, POST, PUT, PATCH and DELETE too: the generated data carries the HTTP method and the request body; a required body is the argument after the parameters, an optional one `-body`, a dict written as JSON by the types of the contract (`exponentialcms::json::encode`) and sent as `application/json` by the http transport.
- Added: List parameters (`style: form, explode: false`) take a Tcl list and are sent comma separated; a `oneOf` of several shapes or a list of several types is checked as any JSON value; validation keywords are read and left to the API.
- Added: `$client resolve $alias` sends the alias as `urlAlias` and as `path`, which kernels from before `urlAlias` require; the stand-in server of the integration tests expects both, and answers a POST with a body.
- Updated: Version 0.0.2 in `pkgIndex.tcl`, `teapot.txt` and `$exponentialcms::VERSION`. The Contract workflow authenticates the kernel API call with the workflow token, and a run dispatched on a branch commits the regenerated client to that branch.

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
