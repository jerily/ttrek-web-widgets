# Widgets in hosted pages

Mount the packages that supply your widgets in the application's `app.json`.
To discover their widgets, look up the provider with `package_info`, open
its `api_file`, and combine `widgets.namespace` with a name under
`widgets.elements`. Each declaration lists its properties and access rule.

## widget collect selection ?selection ...?

Returns a plan containing the collection template and the requested instances.
List each widget explicitly. Collection validates names and properties and
performs zero database reads. Each selection has the form
`{namespace/name ?properties? ?instance_name?}`.

```tcl
proc ::app::dashboard {request params user} {
    set plan [widget collect user/account_actions {blog/recent_posts {limit 3} news}]
    return [render dashboard.jinja {} -widgets $plan]
}
```

Here `news` names this placement of the blog widget. An instance without an
explicit name uses its qualified widget name. Give repeated instances distinct
names. A hosted page can request up to ten instances.

## render template fields -widgets plan

Return the rendered page from the handler. The registry checks access for this
request before invoking each provider. For a guest, the account actions slot
produces no markup. The blog widget reads up to three visible posts. Placements
of the same widget with identical properties share the result within one render.

```jinja
{% include "widgets.jinja" %}
<main>{{ widget("news") }}</main>
<aside>{{ widget("user/account_actions") }}</aside>
```

Use `{% include "widgets/collection.jinja" %}` to render all authorized
instances in order. For a dashboard or tabbed page, include
`widgets/grid.jinja` or `widgets/tabs.jinja`. Supply labels with the typed
field `widget_labels`, for example
`[dict create widget_labels {M {news {S {Latest posts}}}}]`. Load the hosted
stylesheet `/_ttrek/widgets/widgets.css` and JavaScript module
`/_ttrek/widgets/widgets.js` for the interactive layouts.

## Provider callbacks

A provider declares either `prepare` or the pair `query` and `format`.
A bound `prepare` receives `properties request context` and returns typed
template fields directly. A bound `query` receives the same arguments and
returns a limited `tpersist` SELECT. The registry executes it on the mount's
connection and passes the rows to `format`, which returns the typed fields.
The provider's Jinja partial receives those fields as `widget_data`.
