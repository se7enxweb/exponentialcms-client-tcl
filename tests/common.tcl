# Loads the package from this checkout and gives the tests a fake transport that answers from the fixtures.
package require tcltest 2.5
namespace import ::tcltest::*
set ::root [file dirname [file dirname [file normalize [info script]]]]
set ::auto_path [linsert $::auto_path 0 [file join $::root exponentialcms]]
package require exponentialcms

proc fixture {name} {
    set channel [open [file join $::root tests fixtures $name]]
    fconfigure $channel -encoding utf-8
    set text [read $channel]
    close $channel
    return $text
}

# The fake transport: records the request in ::requests and answers the next of ::answers (status headers body).
set ::requests [list]
set ::answers [list]
proc fake {request} {
    lappend ::requests $request
    set answer [lindex $::answers 0]
    set ::answers [lrange $::answers 1 end]
    lassign $answer status headers body
    if {$status eq "fail"} {
        return -code error "connection refused"
    }
    set response [dict create status $status headers $headers body $body]
    if {[dict exists $request callback]} {
        after 0 [list {*}[dict get $request callback] $response ""]
        return
    }
    return $response
}

proc answer {status headers body} {
    lappend ::answers [list $status $headers $body]
}

proc last {key} {
    return [dict get [lindex $::requests end] $key]
}

proc header {name} {
    foreach {key value} [last headers] {
        if {[string equal -nocase $key $name]} {
            return $value
        }
    }
    return ""
}

proc client {args} {
    set ::requests [list]
    set ::answers [list]
    return [exponentialcms::client new -base_url https://www.example.com/api/content/v1 -transport fake {*}$args]
}

proc errorcode {script} {
    if {[catch {uplevel 1 $script} message options]} {
        return [lrange [dict get $options -errorcode] 0 3]
    }
    return ""
}

proc errorinfo {script} {
    catch {uplevel 1 $script} message options
    return [exponentialcms::error_info $options]
}
