# exponentialcms (Tcl)

The Tcl client of the [Exponential](https://github.com/se7enxweb/exponential) content REST API
(`/api/content/v1`), generated from the kernel's headless contract: the OpenAPI 3.1 document every installation serves
at `/api/openapi.json` and the kernel keeps as `share/api/exponential-core.openapi.json` (copied to `schema/`, with
its source commit and schema hash in `schema/SOURCE.json`).

Tcl 8.6 and 9, as the package `exponentialcms` (TclOO). It needs only what Tcl brings, the `http` package, and the
`tls` package for https (Debian and Ubuntu: `tcl-tls`; Tcl 9 needs tcltls 1.8 or later). JSON is read by the
package's own decoder in plain Tcl, which tells JSON `null` apart from the string `"null"` and keeps numbers as they
were written (tcllib's `json::json2dict` makes `null` the string `null`), so tcllib is not needed.

Nothing in `exponentialcms/generated.tcl` is written by hand: `scripts/generate.sh` generates it from the contract
(every schema with its fields, every operation with its parameters, the schema hash), and CI fails when the committed
file differs from what the contract generates. The Contract workflow takes the kernel's current contract every day,
validates it as OpenAPI 3.1, regenerates the client and opens a pull request.

## Install

Download `exponentialcms-tcl-<version>.tar.gz` (or `.zip`) from the
[releases](https://github.com/se7enxweb/exponentialcms-client-tcl/releases) and unpack it into a directory on
`auto_path`; it holds the directory `exponentialcms<version>/` with its `pkgIndex.tcl`. Or, from a clone:

```sh
tclsh install.tcl                 # into [file dirname [info library]], e.g. /usr/share/tcltk or /usr/lib/tcl8.6
tclsh install.tcl ~/lib/tcl       # or any directory; then: lappend auto_path ~/lib/tcl
```

Or put the clone's `exponentialcms/` directory on `auto_path` as it is (`lappend auto_path /path/to/exponentialcms`).
Check the download against `SHA256SUMS` of the release.

There is no central Tcl package registry to install from: ActiveState's TEApot repository is retired, and Tcl
packages are installed by copying them into a directory on `auto_path`. `exponentialcms/teapot.txt` carries the
package's TEApot metadata (name, version, requirements, license) for the tools that still read it, such as
`teacup` and package collections built with them.

## Use

```tcl
package require exponentialcms

set client [exponentialcms::client new \
    -base_url https://www.example.com/api/content/v1 \
    -language eng-GB \
    -token $env(EXPONENTIAL_API_KEY)]

set page [$client list_children 2 -limit 10 -sort PUBLISHED -order DESC]
foreach item [dict get $page items] {
    puts "[dict get $item id] [dict get $item name] [dict get $item classIdentifier]"
    set image [exponentialcms::field $item image]
    if {$image ne ""} { puts "  image [dict get $image url]" }
}

try {
    set content [$client get_content 57]
} trap {EXPONENTIALCMS API 404} {message options} {
    puts "not there, or not readable"
}
```

- Every operation of the contract is a method of the client: `list_classes`, `get_class`, `get_content`,
  `get_content_by_remote_id`, `get_location`, `list_children`, `resolve_path`, `search`, `get_version`,
  `get_open_api_document`. The required parameters are positional, in contract order; the optional ones follow as
  `-name value` pairs by their snake_case name (`-limit`, `-offset`, `-cursor`, `-sort`, `-order`, `-class`,
  `-depth`, `-lang`, `-image_aliases`, `-if_none_match` ...) or by their name in the contract (`-imageAliases`).
  `$client call listChildren -location_id 2 -limit 10` takes every argument by name. Arguments are checked against
  the contract (types, enums, ranges) before anything is sent.
- A call answers the decoded JSON: an object is a dict, an array a list. A member whose value is `null` is left out
  of its object (`dict exists` tells whether it has a value); `null` in a list is the empty string. With
  `-keep_null 1` the member stays, set to the `-null` value (default the empty string).
- An error has the `-errorcode` `{EXPONENTIALCMS KIND status code info}`, so `try ... trap` can pick it by kind,
  status and problem code: `API` (an error answer with RFC 9457 problem details), `STATUS` (an error answer without
  them), `NOT_MODIFIED` (304 to `-if_none_match`), `DECODE` (a success that is not JSON), `TRANSPORT` (no answer:
  connection, TLS, timeout) and `INVALID` (the call itself is wrong; nothing was sent). `exponentialcms::error_info
  $options` gives the info dict: `kind`, `message`, `operation`, `status`, `code`, `title`, `detail`, `request_id`,
  `problem`, `retry_after` (429), `meta`, `body`.
- `$client meta`, or `-meta varName` on a call, gives the headers of the answer: `status`, `etag`, `schema`
  (`X-Exponential-Schema`), `cache_tags`, `request_id`, `rate_limit_remaining`, `retry_after` and `headers`.
  `exponentialcms::schema_matches $meta` compares the server's schema hash with `$exponentialcms::SCHEMA_HASH`, the
  hash this client was generated from.
- ETag: pass `-if_none_match [dict get $meta etag]` of an earlier answer; when the content is unchanged the call
  raises `NOT_MODIFIED`, and the copy you have is current.
- `$client each_child 2 -limit 50 item { ... }` runs the body for every child, following the cursors page by page;
  `break` and `continue` work as in `foreach`.
- `-command callback` makes a call asynchronous: it returns at once and the event loop later runs
  `{*}$callback $value $error $meta` (`$error` is empty, or the info dict of the error). The program needs the
  event loop (`vwait`, or Tk).
- The options of `exponentialcms::client new` (also `exponentialcms::new`): `-base_url`, `-language`,
  `-image_aliases` (a list, or `a,b`), `-token` (a personal API key `expk_...` or an OAuth2 access token; without
  one the requests run as the anonymous user), `-user_agent`, `-timeout` (seconds, 30), `-transport`, `-keep_null`,
  `-null`, `-cafile` (trusted certificates for https; default the system's). `$client configure` and
  `$client cget` change and read them.
- The transport is the `http` package, with `tls` for https (the server name is sent, the certificate must be
  valid). The `http` package sends the User-Agent of `http::config`, so the client sets it there for every request
  of the interpreter. `-transport` takes a command prefix of your own; `exponentialcms/transport.tcl` describes the
  request and the answer it deals in.
- The fields of a content are keyed by the attribute identifier; `exponentialcms::field $content name` reads one.
  `exponentialcms::check ContentPage $page message` checks a value against a schema of the contract;
  `exponentialcms::schemas` and `exponentialcms::operations` are the contract as data.

## Tests

```sh
tclsh tests/all.tcl                                   # tcltest, with a fake transport
python3 tests/integration/mock_server.py 8090 &       # a stand-in for an installation
tclsh tests/integration/run.tcl                       # the http transport against it
tclsh tests/integration/https.tcl                     # https through the tls package (needs the network)
```

CI runs them on Tcl 8.6 (Ubuntu 24.04, Debian 12), Tcl 9.0 (Debian 13) and Tcl 9.1 (Debian forky).

## Your own classes

This client covers the kernel's core contract: the operations and value types every installation has. A class's
content comes as `Content` with its fields as JSON values. For the schemas of your site's own classes, point the
generator at its document: `scripts/generate.sh` with `schema/exponential-core.openapi.json` replaced by
`https://www.example.com/api/openapi.json`.

## Other clients

The same contract, generated for other platforms. The contract itself is described in the
[headless guides](https://github.com/se7enxweb/exponential/tree/main/doc/eng-us/headless) and on
[eZpedia](https://ezpedia.exponential.earth/en/exp/headless).

- Go: [github.com/se7enxweb/exponentialcms-client-go](https://pkg.go.dev/github.com/se7enxweb/exponentialcms-client-go)
- TypeScript: [@exponentialcms/client-typescript](https://www.npmjs.com/package/@exponentialcms/client-typescript) on npm
- Python: [exponentialcms-client](https://pypi.org/project/exponentialcms-client/) on PyPI
- Rust: [exponentialcms-client](https://crates.io/crates/exponentialcms-client) on crates.io
- Ruby: [exponentialcms-client](https://rubygems.org/gems/exponentialcms-client) on RubyGems
- Elixir and Erlang: [exponentialcms-client-elixir](https://github.com/se7enxweb/exponentialcms-client-elixir)
- Dart and Flutter: [exponentialcms_client](https://pub.dev/packages/exponentialcms_client) on pub.dev
- PHP: [se7enxweb/exponentialcms-client-php](https://packagist.org/packages/se7enxweb/exponentialcms-client-php) on Packagist
- Swift and Objective-C: [exponentialcms-client-swift](https://swiftpackageindex.com/se7enxweb/exponentialcms-client-swift) for Swift Package Manager
- Lua: [exponentialcms-client-lua](https://github.com/se7enxweb/exponentialcms-client-lua/releases), Lua 5.1 to 5.4 and LuaJIT, on OpenResty, LuaSocket and Neovim
- C++/Qt (KDE): [exponentialcms-client-qt](https://github.com/se7enxweb/exponentialcms-client-qt)
- Vala/GObject (GNOME): [exponentialcms-client-vala](https://github.com/se7enxweb/exponentialcms-client-vala)
- Haiku: [exponentialcms-client-haiku](https://github.com/se7enxweb/exponentialcms-client-haiku), native C++ on the Network Kit
- Amiga: [exponentialcms-client-amiga](https://github.com/se7enxweb/exponentialcms-client-amiga), AmigaOS 3.x, 4.x and MorphOS
- A Flutter reader app built on the Dart client: [exponentialcms-example-flutter](https://github.com/se7enxweb/exponentialcms-example-flutter)

## Versions

The first version is 0.0.1 (`package require exponentialcms 0.0.1`, `$exponentialcms::VERSION`). A version is a tag
`v<version>` on `main`; a published version is never changed or replaced. The supported Tcl versions only grow in a
new version.

## Licensing

MIT OR LGPL-2.1-or-later OR GPL-2.0-or-later, at your choice. See [LICENSING.md](LICENSING.md).
