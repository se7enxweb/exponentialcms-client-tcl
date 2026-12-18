#!/usr/bin/env tclsh
# The http transport against the stand-in server (tests/integration/mock_server.py on 127.0.0.1:8090):
#   python3 tests/integration/mock_server.py 8090 &
#   tclsh tests/integration/run.tcl ?base_url?
# Loads the package through its pkgIndex.tcl, as an installation does.
set root [file dirname [file dirname [file dirname [file normalize [info script]]]]]
set ::auto_path [linsert $::auto_path 0 $root]
package require exponentialcms

set base [expr {$argc ? [lindex $argv 0] : "http://127.0.0.1:8090/api/content/v1"}]
set failures 0
proc check {name got want} {
    if {$got eq $want} {
        puts "PASS $name"
    } else {
        puts "FAIL $name: got {$got}, want {$want}"
        incr ::failures
    }
}

set client [exponentialcms::client new -base_url $base -language eng-GB -token expk_test -timeout 10]

set version [$client get_version -meta meta]
check "version" [dict get $version kernel] 6.0.15stable
check "schema header" [dict get $meta schema] $exponentialcms::SCHEMA_HASH
check "schema matches" [exponentialcms::schema_matches $meta] 1
check "cache tags" [dict get $meta cache_tags] {c57 l59}
check "token sent" [dict get $meta headers x-seen-authorization] "Bearer expk_test"
check "language sent" [dict get $meta headers x-seen-query] ""

set content [$client get_content 57 -image_aliases {small large}]
set meta [$client meta]
check "content" [dict get $content name] "About us"
check "query" [dict get $meta headers x-seen-query] "lang=eng-GB&imageAliases=small%2Clarge"
check "etag" [dict get $meta etag] {"c57-1"}

try {
    $client get_content 57 -if_none_match [dict get $meta etag]
    check "not modified" "no error" "an error"
} trap {EXPONENTIALCMS NOT_MODIFIED 304} {message options} {
    check "not modified" [dict get [exponentialcms::error_info $options] meta etag] {"c57-1"}
}

try {
    $client get_content 999
    check "not found" "no error" "an error"
} trap {EXPONENTIALCMS API 404 not_found} {message options} {
    check "not found" [dict get [exponentialcms::error_info $options] request_id] req-4711
}

set resolved [$client resolve /about-us]
check "resolve sends urlAlias and path" [dict get $resolved id] 57

set moved [$client editorial_location_move 59 {newParentNodeId 2}]
check "a POST sends its JSON body" [list [dict get $moved status] [dict get $moved nodeId]] {DONE 59}

try {
    $client editorial_location_move 59 {newParentNodeId 3}
    check "a problem answer to a POST" "no error" "an error"
} trap {EXPONENTIALCMS API 400 bad_request} {message options} {
    check "a problem answer to a POST" [dict get [exponentialcms::error_info $options] status] 400
}

set ids [list]
$client each_child 2 -limit 2 item {
    lappend ids [dict get $item id]
    if {[llength $ids] >= 4} break
}
check "each_child" $ids {57 58 57 58}

proc done {value error meta} {
    set ::async [list [dict get $value name] $error [dict get $meta status]]
}
$client get_content 57 -command done
after 10000 {set ::async timeout}
vwait ::async
check "asynchronous" $::async {{About us} {} 200}

set dead [exponentialcms::client new -base_url http://127.0.0.1:1/api/content/v1 -timeout 5]
try {
    $dead get_version
    check "no server" "no error" "an error"
} trap {EXPONENTIALCMS TRANSPORT} {} {
    check "no server" transport transport
}

puts "Tcl [info patchlevel], exponentialcms [package present exponentialcms], http [package present http]"
if {$failures} {
    puts "FAIL $failures check(s)"
    exit 1
}
puts "PASS every check"
