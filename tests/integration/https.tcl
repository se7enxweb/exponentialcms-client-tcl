#!/usr/bin/env tclsh
# The https side of the http transport (the tls package): a valid certificate is accepted with the server name sent,
# a self-signed one is refused. Needs the network: tclsh tests/integration/https.tcl
set root [file dirname [file dirname [file dirname [file normalize [info script]]]]]
set ::auto_path [linsert $::auto_path 0 $root]
package require exponentialcms

set request [dict create method GET headers {Accept text/html User-Agent exponentialcms-client-tcl-test} timeout 20]
set failures 0

set response [exponentialcms::transport::http [dict set request url https://www.example.com/]]
if {[dict get $response status] == 200} {
    puts "PASS https://www.example.com/ answers 200 (tls [package present tls])"
} else {
    puts "FAIL https://www.example.com/ answered [dict get $response status]"
    incr failures
}

if {[catch {exponentialcms::transport::http [dict set request url https://self-signed.badssl.com/]} message]} {
    puts "PASS a self-signed certificate is refused: $message"
} else {
    puts "FAIL a self-signed certificate was accepted"
    incr failures
}
exit [expr {$failures > 0}]
