# Local dashboard demo. One worker owns an ephemeral SQLite store and its keys.
set exampleDir [file dirname [file normalize [info script]]]
source [file join $exampleDir dashboard.tcl]
package require ttrek-web-adapters

proc ::widget_dashboard::local_worker {port} {
    set ::env(ENV) LOCAL
    set db [::ttrek::web::user::connect {db_dialect sqlite sqlite_path :memory:}]
    ::ttrek::web::user::initdb $db {db_dialect sqlite}
    ::ttrek::web::forum::initdb $db
    set store [::ttrek::web::user::create -connection $db -config [dict create db_dialect sqlite \
        tenant demo email_hash_salt dashboard-demo secure_cookies false require_https_origin false \
        require_email_delivery false aws_email_enabled false show_verification_codes true \
        aead [::tink::register_keyset [::tink::aead::create_keyset AES256_GCM]] \
        mac [::tink::register_keyset [::tink::mac::create_keyset HMAC_SHA256]]]]
    variable routes [::tpathexp::router]
    set account [dict get [::ttrek::web::user::mount $routes [dict create options [dict create -store $store -config [dict create \
        prefix /members origin http://localhost:$port enabled_flows password-login default_flow password-login login_after_email_verification true]]]] service]
    set forum [dict get [::ttrek::web::forum::mount $routes [dict create prefix /discuss options [dict create -store $store -user $account]]] service]
    mount $routes $account $forum
    set time [clock seconds]
    set author [::ttrek::web::adapters::public_id user]
    foreach title {{Welcome to the forum} {What are you working on?} {Upcoming meetups}} {
        ::ttrek::web::forum::insert $store web_forum_topics [dict create id [::ttrek::web::forum::new_id topics] \
            author $author title $title body $title created_at [incr time] status published]
    }
}

proc ::widget_dashboard::local_request {context request} {
    variable routes
    try {
        dict set request method [dict get $request httpMethod]
        set result [$routes dispatch $request $context]
    } on error {msg opts} {
        set result [::ttrek::web::core::response 500 {Internal server error} text/plain]
    }
    ::twebserver::return_response [dict get $context conn] $result
}

if {[info exists argv0] && [file normalize $argv0] eq [file normalize [info script]]} {
    set port [expr {[llength $argv] ? [lindex $argv 0] : 8080}]
    if {![string is integer -strict $port] || $port < 1 || $port > 65535} {error "expected a local port"}
    set init [join [list [list set auto_path $::auto_path] [list source [file normalize [info script]]] \
        [list ::widget_dashboard::local_worker $port]] \n]
    set server [::twebserver::create_server [dict create rootdir $exampleDir] ::widget_dashboard::local_request $init]
    try {
        ::twebserver::listen_server -http -host 127.0.0.1 -num_threads 1 $server $port
        puts "Dashboard at http://localhost:$port/dashboard (accounts at /members)"
        flush stdout
        ::twebserver::wait_signal
    } finally {::twebserver::destroy_server $server}
}
