#!/usr/bin/env tclsh
# Installs the package: copies exponentialcms/ as exponentialcms<version>/ into a directory on auto_path.
#   tclsh install.tcl ?directory?
# Without a directory it is the parent of the Tcl library ([file dirname [info library]], on auto_path in a standard
# installation). Afterwards: package require exponentialcms
set source [file join [file dirname [file normalize [info script]]] exponentialcms]
set index [open [file join $source pkgIndex.tcl]]
regexp {package ifneeded exponentialcms (\S+)} [read $index] -> version
close $index
set target [expr {$argc ? [lindex $argv 0] : [file dirname [info library]]}]
set destination [file join $target exponentialcms$version]
file mkdir $target
if {[file exists $destination]} {
    puts stderr "FAIL $destination exists; remove it first to install again"
    exit 1
}
file copy $source $destination
puts "PASS exponentialcms $version installed in $destination"
