package require Tcl 9.1
package require ttrek-web-core 0.2.3
package require tjson 1.0.30
package require jinja2 0.2.0
package require tpersist

namespace eval ::ttrek::web::widgets {
    variable root [file dirname [file dirname [file normalize [info script]]]]
    variable pages {}
    namespace export widget render
}

proc ::ttrek::web::widgets::read_text {path} {
    set channel [open $path r]
    try {chan configure $channel -encoding utf-8 -translation lf; read $channel} finally {close $channel}
}

proc ::ttrek::web::widgets::asset {name} {
    variable root
    set type [dict get {widgets.css text/css widgets.js text/javascript} $name]
    dict create type $type body [read_text [file join $root assets $name]]
}

# Discover exports from installed metadata before loading any package services.
# The host supplies the package names from its trusted mounts.
proc ::ttrek::web::widgets::catalog {packages} {
    set elements {}
    foreach provider $packages {
        lassign [split $provider @] package instance
        set manifest [::ttrek::web::core::manifest $package]
        if {![dict exists $manifest widgets]} continue
        set widgets [dict get $manifest widgets]
        dict for {local element} [dict get $widgets elements] {
            set namespace [dict get $widgets namespace]
            if {$instance ne {}} {append namespace _ $instance}
            set name $namespace/$local
            if {[dict exists $elements $name]} {error "duplicate widget: $name"}
            dict set elements $name $element
        }
    }
    return $elements
}

# Visit properties in declaration order so equivalent inputs share a data read.
proc ::ttrek::web::widgets::properties {name schema supplied} {
    dict for {key value} $supplied {
        if {![dict exists $schema $key]} {error "unknown property $key for $name"}
    }
    set result {}
    dict for {key spec} $schema {
        if {[dict exists $supplied $key]} {
            set value [dict get $supplied $key]
        } elseif {[dict exists $spec default]} {
            set value [dict get $spec default]
        } else {error "missing property $key for $name"}
        if {[dict get $spec type] eq "integer"} {
            if {![regexp {^-?(0|[1-9][0-9]*)$} $value] ||
                ([dict exists $spec minimum] && $value < [dict get $spec minimum]) ||
                ([dict exists $spec maximum] && $value > [dict get $spec maximum])} {
                error "invalid integer property $key for $name"
            }
            set value [expr {$value + 0}]
        }
        dict set result $key $value
    }
    return $result
}

# A plan contains only validated names, public properties and placement keys.
proc ::ttrek::web::widgets::collect {elements args} {
    if {![llength $args]} {error "collect requires at least one explicit namespace/widget"}
    set instances {}
    foreach spec $args {
        if {[llength $spec] ni {1 2 3}} {error "expected {namespace/widget ?properties? ?instance?}"}
        lassign $spec name supplied key
        if {![dict exists $elements $name]} {error "unknown widget: $name"}
        if {[llength $spec] < 3} {
            set key $name
        } elseif {![regexp {^[a-z][a-z0-9_-]*$} $key]} {error "invalid widget instance: $key"}
        if {[dict exists $instances $key]} {error "duplicate widget instance: $key"}
        set props [::ttrek::web::widgets::properties $name [dict get $elements $name properties] $supplied]
        dict set instances $key [list $name $props]
    }
    return [dict create template widgets/collection.jinja instances $instances]
}

# Reconstruct selections at the trust boundary; plans never carry commands.
proc ::ttrek::web::widgets::selections {elements plan} {
    set specs {}
    dict for {key instance} [dict get $plan instances] {
        if {[llength $instance] != 2} {error "invalid widget instance"}
        lassign $instance name props
        set spec [list $name $props]
        if {$key ne $name} {lappend spec $key}
        lappend specs $spec
    }
    dict get [collect $elements {*}$specs] instances
}

# Each object belongs to one application and holds only its mounted providers.
oo::class create ::ttrek::web::widgets::Registry {
    variable authorize elements partials cachedTemplates
    constructor {{accessCommand {}}} {
        set authorize $accessCommand
        set elements {}
        set partials {}
        foreach layout {grid tabs} {
            set path [file join $::ttrek::web::widgets::root templates $layout.jinja]
            dict set partials widgets/$layout.jinja [::ttrek::web::widgets::read_text $path]
        }
    }

    method register {package mount args} {
        set options [::ttrek::web::core::options {-connection {} -templates {}} {*}$args]
        set exports [::ttrek::web::widgets::catalog [list $package]]
        if {![dict size $exports]} {return}
        set template_dir [file join [::ttrek::web::core::directory [lindex [split $package @] 0]] templates]
        set additions {}
        set sources {}
        dict for {name element} $exports {
            if {[dict exists $elements $name]} {error "duplicate widget: $name"}
            foreach key {prepare query format} {
                if {[dict exists $element $key]} {
                    dict set element $key [::ttrek::web::core::bind [dict get $element $key] $mount {}]
                }
            }
            if {[dict exists $element query]} {
                set connection [dict get $options -connection]
                if {$connection eq {}} {error "$name needs a mount connection"}
                dict set element connection $connection
            }
            set template [dict get $element template]
            if {[dict exists $options -templates $template]} {
                set source [dict get $options -templates $template]
            } else {
                set source [::ttrek::web::widgets::read_text [file join $template_dir $template]]
            }
            dict set sources widgets/$name.jinja $source
            dict set additions $name $element
        }
        set partials [dict merge $partials $sources]
        set elements [dict merge $elements $additions]
        unset -nocomplain cachedTemplates
    }

    method list {} {dict keys $elements}

    method collect {args} {::ttrek::web::widgets::collect $elements {*}$args}

    method fields {plan request context {preferredOrder {}}} {
        set instances {}
        set cache {}
        set access {}
        dict for {key instance} [::ttrek::web::widgets::selections $elements $plan] {
            lassign $instance name props
            set element [dict get $elements $name]
            set rule [dict get $element access]
            if {$rule ne {}} {
                if {![dict exists $access $rule]} {
                    dict set access $rule [expr {$authorize ne {} && [{*}$authorize $rule $request $context]}]
                }
                if {![dict get $access $rule]} continue
            }
            if {![dict exists $cache $instance]} {
                if {[dict exists $element query]} {
                    set statement [{*}[dict get $element query] $props $request $context]
                    if {[dict get $statement kind] ne "select" || ![dict exists $statement limit]} {
                        error "$name requires a SELECT with a row limit"
                    }
                    set rows [dict get [::tpersist::db_execute [dict get $element connection] $statement] rows]
                    set data [{*}[dict get $element format] $rows]
                } else {
                    set data [{*}[dict get $element prepare] $props $request $context]
                }
                dict set cache $instance [list M [dict create kind [list S $name] data [list M $data]]]
            }
            dict set instances $key [dict get $cache $instance]
        }
        set remaining $instances
        set order {}
        foreach key $preferredOrder {
            if {[dict exists $remaining $key]} {
                lappend order [list S $key]
                dict unset remaining $key
            }
        }
        foreach key [dict keys $remaining] {lappend order [list S $key]}
        dict create widget_instances [list M $instances] widget_order [list L $order]
    }

    method templates {} {
        if {[info exists cachedTemplates]} {return $cachedTemplates}
        set branches {}
        dict for {name element} $elements {
            append branches [format {{%% if kind == "%s" %%}{%% include "widgets/%s.jinja" %%}{%% endif %%}} $name $name]
        }
        set library "{% macro _render_registered_widget(kind, widget_data) %}${branches}{% endmacro %}"
        append library {{% macro widget(key) %}{% if widget_instances[key] is defined %}{{ _render_registered_widget(widget_instances[key].kind, widget_instances[key].data) }}{% endif %}{% endmacro %}}
        set cachedTemplates [dict merge $partials [dict create widgets.jinja $library widgets/collection.jinja \
            {{% include "widgets.jinja" %}{% for key in widget_order %}{{ widget(key) }}{% endfor %}}]]
    }

    # For a hosted page, only provider templates see the underlying model.
    # The final page renderer receives the authorized presentation of each slot.
    method fragments {plan request context} {
        set fields [my fields $plan $request $context]
        set fragments {}
        set rendered {}
        set templates [my templates]
        dict for {key entry} [lindex [dict get $fields widget_instances] 1] {
            if {![dict exists $rendered $entry]} {
                set value [lindex $entry 1]
                set name widgets/[lindex [dict get $value kind] 1].jinja
                set json [::tjson::typed_to_json [list M [dict create widget_data [dict get $value data]]]]
                set html [::jinja2::render [dict get $templates $name] $json -templates $templates -path $name]
                dict set rendered $entry [list S $html]
            }
            dict set fragments $key [dict get $rendered $entry]
        }
        dict create widget_order [dict get $fields widget_order] widget_fragments [list M $fragments]
    }

    method render {request context templates name fields args} {
        set options [::ttrek::web::core::options {-widgets {} -order {}} {*}$args]
        if {[llength $args]} {
            set fields [dict merge {widget_labels {M {}}} $fields \
                [my fields [dict get $options -widgets] $request $context [dict get $options -order]]]
            set templates [dict merge $templates [my templates]]
        }
        ::jinja2::render [dict get $templates $name] [::tjson::typed_to_json [list M $fields]] -templates $templates -path $name
    }
}

proc ::ttrek::web::widgets::presentation_templates {} {
    variable root
    variable presentationTemplates
    if {![info exists presentationTemplates]} {
        set sources [dict create widgets.jinja {{% macro widget(key) %}{% if widget_fragments[key] is defined %}{{ widget_fragments[key] | safe }}{% endif %}{% endmacro %}} \
            widgets/collection.jinja {{% include "widgets.jinja" %}{% for key in widget_order %}{{ widget(key) }}{% endfor %}}]
        foreach layout {grid tabs} {
            dict set sources widgets/$layout.jinja [read_text [file join $root templates $layout.jinja]]
        }
        set presentationTemplates $sources
    }
    return $presentationTemplates
}

# Bind the two page commands for this router invocation. Nested dispatches and
# concurrent coroutines restore their own bindings on every exit path.
proc ::ttrek::web::widgets::dispatch {registry templates respond handler request context params} {
    variable pages
    set key [info coroutine]
    set previous [dict getdef $pages $key {}]
    dict set pages $key [list $registry $templates $respond $request $context]
    try {
        {*}$handler $request $context $params
    } finally {
        if {$previous eq {}} {dict unset pages $key} else {dict set pages $key $previous}
    }
}

proc ::ttrek::web::widgets::page {} {
    variable pages
    set key [info coroutine]
    if {![dict exists $pages $key]} {error "widget page command outside request dispatch"}
    dict get $pages $key
}

proc ::ttrek::web::widgets::widget {operation args} {
    if {$operation ne "collect"} {error "unknown widget operation: $operation"}
    [lindex [page] 0] collect {*}$args
}

proc ::ttrek::web::widgets::render {name fields args} {
    lassign [page] registry templates respond request context
    set html [$registry render $request $context $templates $name $fields {*}$args]
    {*}$respond 200 $html {text/html; charset=utf-8}
}

package provide ttrek-web-widgets 0.1.3
