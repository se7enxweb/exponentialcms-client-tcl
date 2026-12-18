# The Tcl client of the Exponential content REST API (/api/content/v1), generated from the kernel's core contract.
#
#   package require exponentialcms
#   set client [exponentialcms::client new -base_url https://www.example.com/api/content/v1 -language eng-GB]
#   set content [$client get_content 57]
#   puts [dict get $content name]
#
# Every operation of the contract (generated.tcl) is a method of the client, GET, POST, PUT, PATCH and DELETE alike.
# Its required parameters are positional, in contract order, then the request body when the operation requires one
# (a dict by the names of the API, written as JSON by the types of the contract); the optional ones follow as
# -name value pairs, by their snake_case name (-limit, -cursor, -sort, -lang, -image_aliases, -if_none_match ..., and
# -body for an optional request body). A list parameter is a Tcl list, sent comma separated. A call answers the decoded JSON (dicts and lists) or raises an error
# whose -errorcode is {EXPONENTIALCMS KIND status code info}: KIND is API, STATUS, NOT_MODIFIED, DECODE, TRANSPORT or
# INVALID, info a dict with every detail (exponentialcms::error_info). The headers of the answer are in [$client meta]
# and, with -meta varName, in a variable of the caller. With -command the call returns at once and the answer goes
# to {*}$command $value $error $meta.

package require Tcl 8.6-
package require TclOO

namespace eval ::exponentialcms {
    variable VERSION 0.0.2
    variable USER_AGENT "exponentialcms-client-tcl/0.0.2"
    variable DEFAULT_TIMEOUT 30
    variable dir [file dirname [file normalize [info script]]]
    namespace export client new check field schema_matches error_info schemas operations
}

source -encoding utf-8 [file join $::exponentialcms::dir generated.tcl]
source -encoding utf-8 [file join $::exponentialcms::dir json.tcl]
source -encoding utf-8 [file join $::exponentialcms::dir transport.tcl]

namespace eval ::exponentialcms {
    # The schema hash of the contract this client was generated from (X-Exponential-Schema).
    variable SCHEMA_HASH $::exponentialcms::generated::SCHEMA_HASH
    # Every operation by its method name and by its operationId.
    variable operations_by_name [dict create]
}

apply {{} {
    foreach op $::exponentialcms::generated::operations {
        dict set ::exponentialcms::operations_by_name [dict get $op method] $op
        dict set ::exponentialcms::operations_by_name [dict get $op id] $op
    }
}}

package provide exponentialcms $::exponentialcms::VERSION

# A member of a dict, or the default when it is not there. (Never through expr: expr would rewrite a value that
# looks like a number, such as 1e3 or 0x10.)
proc ::exponentialcms::Get {dict key {default ""}} {
    if {[dict exists $dict $key]} {
        return [dict get $dict $key]
    }
    return $default
}

# An integer header value as it was sent, or the empty string.
proc ::exponentialcms::Integer {text} {
    set text [string trim $text]
    if {[string is entier -strict $text]} {
        return $text
    }
    return ""
}

# Every schema of the contract by name (a dict), and every operation (a list of dicts), as data.
proc ::exponentialcms::schemas {} {
    return $::exponentialcms::generated::schemas
}

proc ::exponentialcms::operations {} {
    return $::exponentialcms::generated::operations
}

# A new client: exponentialcms::new -base_url ... (the same as exponentialcms::client new ...).
proc ::exponentialcms::new {args} {
    return [uplevel 1 [list ::exponentialcms::client new {*}$args]]
}

# Raises the error of a request. info is a dict with at least kind and message.
proc ::exponentialcms::Fail {info} {
    foreach {key default} {status 0 code "" operation "" meta ""} {
        if {![dict exists $info $key]} {
            dict set info $key $default
        }
    }
    set kind [string toupper [dict get $info kind]]
    return -code error -errorcode [list EXPONENTIALCMS $kind [dict get $info status] [dict get $info code] $info] \
        "exponentialcms: [dict get $info message]"
}

# The info dict of an error of this client, from the return options of catch or try (or from -errorcode itself);
# empty for any other error.
#   kind        api, status, not_modified, decode, transport or invalid
#   message     what went wrong
#   operation   the operationId
#   status      the HTTP status (0 when there was no answer)
#   code, title, detail, request_id, problem   the problem details (RFC 9457) of an api error
#   retry_after seconds to wait (429), when the server said
#   meta        the headers of the answer (see meta)
#   body        the body of a status or decode error
proc ::exponentialcms::error_info {options} {
    set errorcode $options
    if {[dict exists $options -errorcode]} {
        set errorcode [dict get $options -errorcode]
    }
    if {[lindex $errorcode 0] ne "EXPONENTIALCMS" || [llength $errorcode] != 5} {
        return ""
    }
    return [lindex $errorcode 4]
}

# What the headers of an answer say: status, etag, schema (X-Exponential-Schema), cache_tags (a list), request_id,
# rate_limit_remaining, retry_after (empty when not said) and headers (a dict, names in lower case).
proc ::exponentialcms::Meta {status headers} {
    set get {{headers name} {
        ::exponentialcms::Get $headers $name
    }}
    set tags [list]
    foreach tag [split [apply $get $headers x-exponential-cache-tags] ", \t"] {
        if {$tag ne ""} {
            lappend tags $tag
        }
    }
    set retry [string trim [apply $get $headers retry-after]]
    set remaining [string trim [apply $get $headers x-ratelimit-remaining]]
    return [dict create \
        status $status \
        etag [apply $get $headers etag] \
        schema [apply $get $headers x-exponential-schema] \
        cache_tags $tags \
        request_id [apply $get $headers x-request-id] \
        rate_limit_remaining [::exponentialcms::Integer $remaining] \
        retry_after [::exponentialcms::Integer $retry] \
        headers $headers]
}

# Does the schema hash of an answer (the meta of a call) match the one this client was generated from? 1 or 0, and
# the empty string when the answer did not say.
proc ::exponentialcms::schema_matches {meta} {
    set schema [::exponentialcms::Get $meta schema]
    if {$schema eq ""} {
        return ""
    }
    return [expr {$schema eq $::exponentialcms::SCHEMA_HASH}]
}

# A field of a content (its fields by attribute identifier); the empty string when it is not there.
proc ::exponentialcms::field {content name} {
    if {[catch {dict exists $content fields $name} found] || !$found} {
        return ""
    }
    return [dict get $content fields $name]
}

# Does a decoded value follow a schema of the contract? 1, or 0 with the place where it does not in messageVar.
# Members the schema does not name are allowed (a newer installation may send more), and an enum of an answer is
# open (a newer installation may send a value this client does not know).
proc ::exponentialcms::check {schema value {messageVar ""}} {
    if {$messageVar ne ""} {
        upvar 1 $messageVar message
    }
    set message ""
    if {![dict exists $::exponentialcms::generated::schemas $schema]} {
        set message "no schema $schema"
        return 0
    }
    set message [Check [dict create kind ref name $schema] $value $schema]
    return [expr {$message eq ""}]
}

proc ::exponentialcms::Check {type value path} {
    set kind [dict get $type kind]
    switch -exact -- $kind {
        null {
            return [Check [dict get $type of] $value $path]
        }
        integer {
            if {![string is entier -strict $value]} {
                return "$path is not an integer"
            }
        }
        number {
            if {![string is double -strict $value]} {
                return "$path is not a number"
            }
        }
        boolean {
            if {$value ni {true false}} {
                return "$path is not a boolean"
            }
        }
        string - datetime - enum - any {
        }
        map {
            if {[catch {dict size $value}]} {
                return "$path is not an object"
            }
        }
        list {
            if {![string is list $value]} {
                return "$path is not a list"
            }
            set index 0
            foreach item $value {
                set message [Check [dict get $type of] $item "$path\[$index\]"]
                if {$message ne ""} {
                    return $message
                }
                incr index
            }
        }
        ref {
            set name [dict get $type name]
            set schema [dict get $::exponentialcms::generated::schemas $name]
            switch -exact -- [dict get $schema kind] {
                alias {
                    return [Check [dict get $schema type] $value $path]
                }
                enum {
                    return ""
                }
            }
            if {[catch {dict size $value}]} {
                return "$path is not an object ($name)"
            }
            foreach field [dict get $schema fields] {
                set member [dict get $field name]
                set fieldType [dict get $field type]
                if {![dict exists $value $member]} {
                    if {[dict get $field required] && [dict get $fieldType kind] ne "null"} {
                        return "$path.$member is missing ($name)"
                    }
                    continue
                }
                set message [Check $fieldType [dict get $value $member] "$path.$member"]
                if {$message ne ""} {
                    return $message
                }
            }
        }
    }
    return ""
}

# Percent-encoding (RFC 3986: everything but the unreserved characters), of the UTF-8 bytes.
proc ::exponentialcms::Encode {value} {
    set out ""
    foreach byte [split [encoding convertto utf-8 $value] ""] {
        if {[regexp {^[A-Za-z0-9._~-]$} $byte]} {
            append out $byte
        } else {
            append out [format %%%02X [scan $byte %c]]
        }
    }
    return $out
}

oo::class create ::exponentialcms::client {
    variable Options LastMeta

    # Options:
    #   -base_url       the API, e.g. https://www.example.com/api/content/v1 (required; a single argument is it)
    #   -language       the translation every request reads unless it sets -lang (eng-GB)
    #   -image_aliases  the image aliases every request lists unless it sets -image_aliases (a list, or "a,b")
    #   -token          a personal API key (expk_...) or an OAuth2 access token; without it requests run as anonymous
    #   -user_agent     the User-Agent (default exponentialcms-client-tcl/<version>)
    #   -timeout        seconds (default 30)
    #   -transport      a command prefix (default exponentialcms::transport::http; see transport.tcl)
    #   -keep_null      1 keeps the members of an object whose value is JSON null, set to the -null value
    #   -null           the value JSON null becomes in a list, and with -keep_null in an object (default "")
    #   -cafile         a file of trusted certificates for https (default: the system's)
    constructor {args} {
        if {[llength $args] % 2 && [string index [lindex $args 0] 0] ne "-"} {
            set args [list -base_url {*}$args]
        }
        set Options [dict create -base_url "" -language "" -image_aliases "" -token "" \
            -user_agent $::exponentialcms::USER_AGENT -timeout $::exponentialcms::DEFAULT_TIMEOUT \
            -transport ::exponentialcms::transport::http -keep_null 0 -null "" -cafile ""]
        set LastMeta ""
        my configure {*}$args
        if {[dict get $Options -base_url] eq ""} {
            return -code error "exponentialcms: -base_url is required"
        }
    }

    method configure {args} {
        if {[llength $args] == 0} {
            return $Options
        }
        if {[llength $args] % 2} {
            return -code error "exponentialcms: options go in -name value pairs"
        }
        foreach {name value} $args {
            if {![dict exists $Options $name]} {
                return -code error "exponentialcms: unknown option $name, expected one of [join [dict keys $Options] {, }]"
            }
            switch -exact -- $name {
                -base_url {
                    set value [string trimright [string trim $value] /]
                    if {![regexp {^https?://[^/]+} $value]} {
                        return -code error "exponentialcms: -base_url is not an http or https address: $value"
                    }
                }
                -image_aliases {
                    set value [join $value ,]
                }
                -timeout {
                    if {![string is double -strict $value] || $value <= 0} {
                        return -code error "exponentialcms: -timeout is a number of seconds"
                    }
                }
                -keep_null {
                    if {![string is boolean -strict $value]} {
                        return -code error "exponentialcms: -keep_null is a boolean"
                    }
                }
            }
            dict set Options $name $value
        }
        return
    }

    method cget {name} {
        if {![dict exists $Options $name]} {
            return -code error "exponentialcms: unknown option $name"
        }
        return [dict get $Options $name]
    }

    # The meta of the last answer (see exponentialcms::Meta).
    method meta {} {
        return $LastMeta
    }

    # Runs an operation by its method name or operationId, with every argument as -name value:
    #   $client call listChildren -location_id 2 -limit 10
    method call {name args} {
        return [my Run $name $args 1]
    }

    # The content at a URL alias (/about-us; / is the root of the siteaccess), with the options of resolve_path:
    #   $client resolve /about-us -lang eng-GB
    # The alias is sent as urlAlias and as path: a current kernel takes urlAlias when both are there, and an older
    # one, which asks for path, still answers.
    method resolve {alias args} {
        return [my Run resolve_path [list {*}$args -url_alias $alias -path $alias] 0]
    }

    # Every child of a location, following the cursors page by page:
    #   $client each_child 2 -limit 50 item { puts [dict get $item name] }
    # The options are those of list_children except -cursor and -offset; break and continue work as in foreach.
    method each_child {location_id args} {
        if {[llength $args] < 2} {
            return -code error "exponentialcms: each_child location_id ?-option value ...? varName body"
        }
        set body [lindex $args end]
        set varName [lindex $args end-1]
        set options [lrange $args 0 end-2]
        foreach {name value} $options {
            if {$name in {-cursor -offset -command -meta}} {
                return -code error "exponentialcms: each_child does not take $name"
            }
        }
        upvar 1 $varName item
        set null [dict get $Options -null]
        set cursor ""
        while 1 {
            set arguments [list $location_id {*}$options]
            if {$cursor ne ""} {
                lappend arguments -cursor $cursor
            }
            set page [my Run list_children $arguments 0]
            set items [::exponentialcms::Get $page items]
            foreach entry $items {
                set item $entry
                set code [catch {uplevel 1 $body} result returnOptions]
                switch -exact -- $code {
                    0 - 4 {}
                    3 { return }
                    default {
                        dict incr returnOptions -level
                        return -options $returnOptions $result
                    }
                }
            }
            set cursor [::exponentialcms::Get $page nextCursor]
            if {$cursor eq "" || $cursor eq $null || [llength $items] == 0} {
                return
            }
        }
    }

    # Runs an operation. arguments: the required parameters by position, then -name value pairs (byname: only the
    # pairs). The caller of the method that called Run is two levels up (-meta).
    method Run {name arguments byname} {
        if {![dict exists $::exponentialcms::operations_by_name $name]} {
            ::exponentialcms::Fail [dict create kind invalid message "no operation $name"]
        }
        set op [dict get $::exponentialcms::operations_by_name $name]
        set required [list]
        foreach param [dict get $op params] {
            if {[dict get $param required]} {
                lappend required [dict get $param name]
            }
        }
        # a required request body is the argument after the required parameters
        set hasBody [dict exists $op body]
        if {$hasBody && [dict get $op body required]} {
            lappend required body
        }
        set values [dict create]
        if {!$byname} {
            set count [llength $required]
            if {[llength $arguments] < $count} {
                my Invalid $op "expects [join $required {, }] ([llength $arguments] given)"
            }
            foreach param $required value [lrange $arguments 0 [expr {$count - 1}]] {
                dict set values $param $value
            }
            set arguments [lrange $arguments $count end]
        }
        if {[llength $arguments] % 2} {
            my Invalid $op "the options go in -name value pairs"
        }
        set command ""
        set metaVar ""
        foreach {option value} $arguments {
            switch -exact -- $option {
                -command { set command $value }
                -meta { set metaVar $value }
                -body {
                    if {!$hasBody} {
                        my Invalid $op "no parameter -body"
                    }
                    dict set values body $value
                }
                default {
                    set key [string range $option 1 end]
                    set found ""
                    foreach param [dict get $op params] {
                        if {$key eq [dict get $param name] || $key eq [dict get $param wire]} {
                            set found [dict get $param name]
                        }
                    }
                    if {[string index $option 0] ne "-" || $found eq ""} {
                        my Invalid $op "no parameter $option"
                    }
                    dict set values $found $value
                }
            }
        }
        if {$metaVar ne ""} {
            upvar 2 $metaVar metaValue
            set metaValue ""
        }
        if {$command ne ""} {
            if {[catch {my Request $op $values} request options]} {
                after 0 [list {*}$command "" [::exponentialcms::error_info $options] ""]
                return
            }
            dict set request callback [list [namespace which my] Answered $op $command]
            if {[catch {{*}[dict get $Options -transport] $request} message]} {
                my Answered $op $command "" $message
            }
            return
        }
        set request [my Request $op $values]
        if {[catch {{*}[dict get $Options -transport] $request} response]} {
            ::exponentialcms::Fail [dict create kind transport operation [dict get $op id] \
                message "[dict get $op id]: $response"]
        }
        try {
            return [my Read $op $response]
        } finally {
            if {$metaVar ne ""} {
                set metaValue $LastMeta
            }
        }
    }

    method Answered {op command response message} {
        if {$response eq "" && $message ne ""} {
            set info [dict create kind transport operation [dict get $op id] status 0 code "" meta "" \
                message "[dict get $op id]: $message"]
            {*}$command "" $info ""
            return
        }
        if {[catch {my Read $op $response} value options]} {
            {*}$command "" [::exponentialcms::error_info $options] $LastMeta
            return
        }
        {*}$command $value "" $LastMeta
    }

    method Invalid {op message} {
        ::exponentialcms::Fail [dict create kind invalid operation [dict get $op id] \
            message "[dict get $op method]: $message"]
    }

    # The text a parameter is sent as; an invalid error when the value does not fit the contract.
    method Text {op param value} {
        set name [dict get $param name]
        set type [dict get $param type]
        switch -exact -- [dict get $type kind] {
            list {
                # style form, explode false: the values percent-encoded, comma separated (encoded already)
                if {![string is list $value]} {
                    my Invalid $op "$name must be a list"
                }
                set item [dict replace $param type [dict get $type of]]
                set texts [list]
                foreach entry $value {
                    lappend texts [::exponentialcms::Encode [my Text $op $item $entry]]
                }
                return [join $texts ,]
            }
            integer {
                if {![string is entier -strict $value]} {
                    my Invalid $op "$name must be an integer"
                }
                if {[dict exists $param minimum] && $value < [dict get $param minimum]} {
                    my Invalid $op "$name must be at least [dict get $param minimum]"
                }
                if {[dict exists $param maximum] && $value > [dict get $param maximum]} {
                    my Invalid $op "$name must be at most [dict get $param maximum]"
                }
                return [format %lld $value]
            }
            number {
                if {![string is double -strict $value]} {
                    my Invalid $op "$name must be a number"
                }
                return $value
            }
            boolean {
                if {![string is boolean -strict $value]} {
                    my Invalid $op "$name must be a boolean"
                }
                return [expr {$value ? "true" : "false"}]
            }
            enum {
                set allowed [dict get $::exponentialcms::generated::schemas [dict get $type name] values]
                if {$value ni $allowed} {
                    my Invalid $op "$name must be one of [join $allowed {, }]"
                }
                return $value
            }
        }
        return $value
    }

    # The request of an operation (a dict, see transport.tcl).
    method Request {op values} {
        set texts [dict create]
        foreach param [dict get $op params] {
            set name [dict get $param name]
            if {[dict exists $values $name]} {
                set value [dict get $values $name]
            } elseif {$name eq "lang" && [dict get $Options -language] ne ""} {
                set value [dict get $Options -language]
            } elseif {$name eq "image_aliases" && [dict get $Options -image_aliases] ne ""} {
                set value [dict get $Options -image_aliases]
            } elseif {[dict get $param required]} {
                my Invalid $op "$name is required"
            } else {
                continue
            }
            if {$name eq "image_aliases"} {
                set value [join $value ,]
            }
            dict set texts $name [my Text $op $param $value]
        }
        set path [list]
        foreach segment [dict get $op segments] {
            lassign $segment kind value
            if {$kind eq "param"} {
                lappend path [::exponentialcms::Encode [dict get $texts $value]]
            } else {
                lappend path $value
            }
        }
        set headers [list Accept "application/json, application/problem+json" \
            User-Agent [dict get $Options -user_agent]]
        if {[dict get $Options -token] ne ""} {
            lappend headers Authorization "Bearer [dict get $Options -token]"
        }
        set query [list]
        foreach param [dict get $op params] {
            set name [dict get $param name]
            if {![dict exists $texts $name]} {
                continue
            }
            switch -exact -- [dict get $param location] {
                query {
                    set text [dict get $texts $name]
                    if {[dict get $param type kind] ne "list"} {
                        set text [::exponentialcms::Encode $text]
                    }
                    lappend query "[::exponentialcms::Encode [dict get $param wire]]=$text"
                }
                header {
                    lappend headers [dict get $param wire] [dict get $texts $name]
                }
            }
        }
        set url "[dict get $Options -base_url]/[join $path /]"
        if {[llength $query]} {
            append url ?[join $query &]
        }
        set request [dict create method [::exponentialcms::Get $op http_method GET] url $url headers $headers \
            timeout [dict get $Options -timeout] cafile [dict get $Options -cafile]]
        if {[dict exists $op body]} {
            if {[dict exists $values body]} {
                if {[catch {::exponentialcms::json::encode [dict get $op body type] [dict get $values body]} json]} {
                    my Invalid $op [string map {"exponentialcms: " ""} $json]
                }
                dict lappend request headers Content-Type application/json
                dict set request body $json
            } elseif {[dict get $op body required]} {
                my Invalid $op "body is required"
            }
        }
        return $request
    }

    # The value of an answer, or the error it is.
    method Read {op response} {
        set id [dict get $op id]
        set status [dict get $response status]
        set headers [::exponentialcms::Get $response headers]
        set lower [dict create]
        dict for {name value} $headers {
            dict set lower [string tolower $name] $value
        }
        set body [::exponentialcms::Get $response body]
        set meta [::exponentialcms::Meta $status $lower]
        set LastMeta $meta
        set keep [dict get $Options -keep_null]
        set null [dict get $Options -null]
        if {$status == 304} {
            ::exponentialcms::Fail [dict create kind not_modified operation $id status 304 meta $meta \
                message "$id: not modified (304)"]
        }
        if {$status >= 200 && $status < 300} {
            if {[catch {::exponentialcms::json::decode $body $keep $null} value]} {
                ::exponentialcms::Fail [dict create kind decode operation $id status $status meta $meta body $body \
                    message "$id: the answer is not JSON: $value"]
            }
            return $value
        }
        set retry [dict get $meta retry_after]
        if {![catch {::exponentialcms::json::decode $body} problem]
                && ![catch {dict size $problem}]
                && [dict exists $problem code] && [dict exists $problem title]} {
            set info [dict create kind api operation $id status $status meta $meta problem $problem \
                code [dict get $problem code] title [dict get $problem title] retry_after $retry]
            foreach {key member} {detail detail request_id requestId} {
                dict set info $key [::exponentialcms::Get $problem $member]
            }
            set what [dict get $info detail]
            if {$what eq ""} {
                set what [dict get $info title]
            }
            dict set info message "$id $status [dict get $info code]: $what"
            ::exponentialcms::Fail $info
        }
        ::exponentialcms::Fail [dict create kind status operation $id status $status meta $meta body $body \
            retry_after $retry message "$id answered $status"]
    }
}

# A method for every operation of the contract.
apply {{} {
    foreach op $::exponentialcms::generated::operations {
        set method [dict get $op method]
        oo::define ::exponentialcms::client method $method {args} "my Run $method \$args 0"
    }
}}
