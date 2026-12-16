# The package index of exponentialcms (Tcl 8.6 and 9): put the directory that holds this directory on auto_path, or
# this directory itself, then: package require exponentialcms
if {![package vsatisfies [package provide Tcl] 8.6-]} {return}
package ifneeded exponentialcms 0.0.1 [list source -encoding utf-8 [file join $dir exponentialcms.tcl]]
