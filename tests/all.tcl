#!/usr/bin/env tclsh
# Runs every *.test file of this directory: tclsh tests/all.tcl (exit status 1 when a test fails).
package require Tcl 8.6-
package require tcltest 2.5
::tcltest::configure -testdir [file dirname [file normalize [info script]]] -singleproc 1 {*}$argv
exit [::tcltest::runAllTests]
