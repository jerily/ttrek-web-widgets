if {![package vsatisfies [package provide Tcl] 9.1-10]} {return}
package ifneeded ttrek-web-widgets 0.2.1 [list source [file join $dir library widgets.tcl]]
package ifneeded ttrek-web-widgets::manifest 0.2.1 [list apply {{dir} {
    package require ttrek-web-core 0.3.3
    ::ttrek::web::core::register ttrek-web-widgets $dir
    package provide ttrek-web-widgets::manifest 0.2.1
}} $dir]
