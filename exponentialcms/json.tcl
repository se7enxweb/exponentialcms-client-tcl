# A JSON decoder in plain Tcl for the answers of the API: an object becomes a dict, an array a list, a string, a
# number, true and false the value as written. JSON null is told apart from the string "null": a member whose value
# is null is left out of its object (or, with keep_null, set to the null value), and null in an array becomes the
# null value (default the empty string).
#
#   exponentialcms::json::decode $text ?keep_null? ?null?

namespace eval ::exponentialcms::json {
    namespace export decode
}

proc ::exponentialcms::json::decode {text {keep_null 0} {null ""}} {
    set i 0
    set isnull 0
    set value [Value $text i isnull $keep_null $null]
    Space $text i
    if {$i < [string length $text]} {
        return -code error "exponentialcms: unexpected [Near $text $i] after the JSON value"
    }
    if {$isnull} {
        return $null
    }
    return $value
}

proc ::exponentialcms::json::Near {text i} {
    if {$i >= [string length $text]} {
        return "end of text"
    }
    return "\"[string range $text $i [expr {$i + 15}]]\" at offset $i"
}

proc ::exponentialcms::json::Space {text iVar} {
    upvar 1 $iVar i
    if {[regexp -start $i -indices {\A[ \t\r\n]+} $text match]} {
        set i [expr {[lindex $match 1] + 1}]
    }
}

proc ::exponentialcms::json::Value {text iVar nullVar keep_null null} {
    upvar 1 $iVar i $nullVar isnull
    set isnull 0
    Space $text i
    set c [string index $text $i]
    switch -exact -- $c {
        "\{" {
            incr i
            set result [dict create]
            Space $text i
            if {[string index $text $i] eq "\}"} {
                incr i
                return $result
            }
            while 1 {
                Space $text i
                if {[string index $text $i] ne "\""} {
                    return -code error "exponentialcms: expected a member name, found [Near $text $i]"
                }
                set key [String $text i]
                Space $text i
                if {[string index $text $i] ne ":"} {
                    return -code error "exponentialcms: expected \":\", found [Near $text $i]"
                }
                incr i
                set member 0
                set value [Value $text i member $keep_null $null]
                if {!$member} {
                    dict set result $key $value
                } elseif {$keep_null} {
                    dict set result $key $null
                } elseif {[dict exists $result $key]} {
                    dict unset result $key
                }
                Space $text i
                set c [string index $text $i]
                incr i
                if {$c eq "\}"} {
                    return $result
                }
                if {$c ne ","} {
                    return -code error "exponentialcms: expected \",\" or \"\}\", found [Near $text [expr {$i - 1}]]"
                }
            }
        }
        "\[" {
            incr i
            set result [list]
            Space $text i
            if {[string index $text $i] eq "\]"} {
                incr i
                return $result
            }
            while 1 {
                set item 0
                set value [Value $text i item $keep_null $null]
                if {$item} {
                    lappend result $null
                } else {
                    lappend result $value
                }
                Space $text i
                set c [string index $text $i]
                incr i
                if {$c eq "\]"} {
                    return $result
                }
                if {$c ne ","} {
                    return -code error "exponentialcms: expected \",\" or \"\]\", found [Near $text [expr {$i - 1}]]"
                }
            }
        }
        "\"" {
            return [String $text i]
        }
        "t" - "f" - "n" {
            foreach literal {true false null} {
                set end [expr {$i + [string length $literal] - 1}]
                if {[string range $text $i $end] eq $literal} {
                    set i [expr {$end + 1}]
                    if {$literal eq "null"} {
                        set isnull 1
                        return $null
                    }
                    return $literal
                }
            }
        }
        default {
            if {[regexp -start $i {\A-?(?:0|[1-9][0-9]*)(?:\.[0-9]+)?(?:[eE][+-]?[0-9]+)?} $text number]} {
                incr i [string length $number]
                return $number
            }
        }
    }
    return -code error "exponentialcms: expected a JSON value, found [Near $text $i]"
}

# A string at $i (the opening quote), with its escapes resolved; $i moves past the closing quote.
proc ::exponentialcms::json::String {text iVar} {
    upvar 1 $iVar i
    set start [expr {$i + 1}]
    set from $start
    while 1 {
        set quote [string first "\"" $text $from]
        if {$quote < 0} {
            return -code error "exponentialcms: a string is not closed (offset $i)"
        }
        set k [expr {$quote - 1}]
        set backslashes 0
        while {$k >= $start && [string index $text $k] eq "\\"} {
            incr backslashes
            incr k -1
        }
        if {$backslashes % 2 == 0} {
            break
        }
        set from [expr {$quote + 1}]
    }
    set raw [string range $text $start [expr {$quote - 1}]]
    set i [expr {$quote + 1}]
    if {[string first "\\" $raw] < 0} {
        return $raw
    }
    if {![regexp {^(?:[^\\]|\\["\\/bfnrt]|\\u[0-9A-Fa-f]{4})*$} $raw]} {
        return -code error "exponentialcms: a string has an escape that is not JSON (offset [expr {$start - 1}])"
    }
    # A surrogate pair (\ud83d\ude00) is one character beyond the Basic Multilingual Plane
    while {[regexp -indices {\\u([dD][89abAB][0-9A-Fa-f]{2})\\u([dD][c-fC-F][0-9A-Fa-f]{2})} $raw match high low]} {
        set h [scan [string range $raw {*}$high] %x]
        set l [scan [string range $raw {*}$low] %x]
        set code [expr {0x10000 + (($h - 0xD800) << 10) + ($l - 0xDC00)}]
        set raw [string replace $raw {*}$match [format "\\U%08X" $code]]
    }
    # Only the JSON escapes are left, and each of them means the same in Tcl
    return [subst -nocommands -novariables $raw]
}
