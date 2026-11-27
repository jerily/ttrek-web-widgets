if {![package vsatisfies [package provide Tcl] 9.1-10]} {return}
package ifneeded ttrek-web-widgets 0.1.1 [list source [file join $dir library widgets.tcl]]
