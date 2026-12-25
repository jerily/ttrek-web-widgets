package require ttrek-web-widgets 0.2.1
package require ttrek-web-user 3.0.0
package require ttrek-web-forum 2.0.0

namespace eval ::widget_dashboard {
    variable directory [file dirname [file normalize [info script]]]
    namespace import ::ttrek::web::widgets::widget ::ttrek::web::widgets::render
}

# Add the dashboard to a router with account and forum mounts. The caller owns
# the returned registry and destroys it when it releases the mounts.
proc ::widget_dashboard::mount {router accounts forum} {
    variable directory
    set registry [::ttrek::web::widgets::Registry new [list ::ttrek::web::user::widget_access $accounts]]
    try {
        $registry register ttrek-web-user $accounts -templates [dict get $accounts -templates]
        $registry register ttrek-web-forum $forum -connection [dict get $forum -store -connection] \
            -templates [dict get $forum -templates]
        set templates [dict create dashboard.jinja [::ttrek::web::widgets::read_text [file join [file dirname $directory] templates dashboard.jinja]]]
        set handler [list ::ttrek::web::widgets::dispatch $registry $templates \
            ::ttrek::web::core::response ::widget_dashboard::page]
        $router add GET /dashboard [list ::ttrek::web::user::request_dispatch $handler] -strict true
        ::ttrek::web::core::install_component_routes $router
        foreach name {widgets.css widgets.js} {
            set asset [::ttrek::web::widgets::asset $name]
            $router add GET /dashboard/$name [list ::widget_dashboard::asset $asset] -strict true
        }
        return $registry
    } on error {msg opts} {$registry destroy; return -options $opts $msg}
}

proc ::widget_dashboard::page {request context params} {
    set plan [widget collect user/account_actions {forum/recent_discussions {limit 5}}]
    set labels [::ttrek::web::user::text_fields [dict create user/account_actions widgets_ui:your_account forum/recent_discussions widgets_ui:recent_discussions]]
    render dashboard.jinja [dict create widget_label_keys [list M $labels]] -widgets $plan
}

proc ::widget_dashboard::asset {asset request context params} {
    ::ttrek::web::core::response 200 [dict get $asset body] [dict get $asset type]
}
