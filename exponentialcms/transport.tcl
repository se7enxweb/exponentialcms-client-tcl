# The transport of the client: the http package of Tcl, and the tls package for https.
#
# A transport is a command prefix. The client calls it with one argument, the request, a dict:
#   method    GET, POST, PUT, PATCH or DELETE
#   body      (only with a request body) its JSON text; the headers then have Content-Type
#   url       the full address with the query
#   headers   a list of name value pairs
#   timeout   seconds
#   cafile    a file of trusted certificates for https, or empty for the system's
#   callback  (only for an asynchronous call) a command prefix
# Without callback it answers a dict: status (the HTTP status code), headers (a dict, names in lower case) and body
# (the text, decoded from UTF-8), or raises an error when there is no answer. With callback it returns at once and
# later calls {*}$callback $response "" or, when there is no answer, {*}$callback "" $message.

namespace eval ::exponentialcms::transport {}

proc ::exponentialcms::transport::http {request} {
    package require http 2.9-
    set url [dict get $request url]
    if {[string match -nocase https://* $url]} {
        set cafile ""
        if {[dict exists $request cafile]} {
            set cafile [dict get $request cafile]
        }
        Tls $cafile
    }
    set headers [list]
    set type ""
    foreach {name value} [dict get $request headers] {
        if {[string equal -nocase $name User-Agent]} {
            # The http package sends the User-Agent of http::config, for every request of the interpreter
            ::http::config -useragent $value
        } elseif {[string equal -nocase $name Content-Type]} {
            # sent by -type
            set type $value
        } else {
            lappend headers $name $value
        }
    }
    set method GET
    if {[dict exists $request method]} {
        set method [dict get $request method]
    }
    set options [list -method $method -headers $headers -binary 1 -keepalive 0 \
        -timeout [expr {int(ceil([dict get $request timeout] * 1000))}]]
    if {[dict exists $request body]} {
        lappend options -query [encoding convertto utf-8 [dict get $request body]] \
            -type [expr {$type eq "" ? "application/json" : $type}]
    }
    if {[dict exists $request callback]} {
        set callback [dict get $request callback]
        lappend options -command [list ::exponentialcms::transport::Done $callback]
        if {[catch {::http::geturl $url {*}$options} message]} {
            after 0 [list {*}$callback "" $message]
        }
        return
    }
    set token [::http::geturl $url {*}$options]
    try {
        return [Response $token]
    } finally {
        ::http::cleanup $token
    }
}

# https through the tls package: the server name is sent (SNI) and its certificate must be valid.
proc ::exponentialcms::transport::Tls {cafile} {
    package require tls
    set command [list ::tls::socket -autoservername true -require true]
    if {$cafile eq ""} {
        # tls before 1.8 does not read OpenSSL's default store: name the system's bundle where there is one
        foreach candidate {
            /etc/ssl/certs/ca-certificates.crt
            /etc/pki/tls/certs/ca-bundle.crt
            /etc/ssl/ca-bundle.pem
            /etc/ssl/cert.pem
            /usr/local/etc/ssl/cert.pem
        } {
            if {[file readable $candidate]} {
                set cafile $candidate
                break
            }
        }
    }
    if {$cafile ne ""} {
        lappend command -cafile $cafile
    }
    ::http::register https 443 $command
}

proc ::exponentialcms::transport::Response {token} {
    set state [::http::status $token]
    if {$state ne "ok"} {
        set message [::http::error $token]
        if {$message eq ""} {
            set message [expr {$state eq "timeout" ? "timeout" : "the connection ended ($state)"}]
        }
        return -code error $message
    }
    set headers [dict create]
    foreach {name value} [::http::meta $token] {
        set name [string tolower $name]
        if {[dict exists $headers $name]} {
            set value "[dict get $headers $name], $value"
        }
        dict set headers $name $value
    }
    set body [::http::data $token]
    if {[catch {encoding convertfrom utf-8 $body} text]} {
        return -code error "the answer is not UTF-8: $text"
    }
    return [dict create status [::http::ncode $token] headers $headers body $text]
}

proc ::exponentialcms::transport::Done {callback token} {
    if {[catch {Response $token} response]} {
        set message $response
        set response ""
    } else {
        set message ""
    }
    ::http::cleanup $token
    {*}$callback $response $message
}
