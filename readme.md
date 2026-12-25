# ttrek-web-widgets

Compose widgets from mounted Tcl packages in a Jinja page. The provider chooses a public name such as `forum/recent_discussions`, declares access and properties in its installed `app.json`, and supplies the presentation. A page lists each widget it wants.

For hosted page handlers and Jinja layout examples, see the [widget manual](https://github.com/jerily/ttrek.ai/blob/main/docs/widgets.md).

## Use widgets on a page

```tcl
set plan [widget collect user/account_actions {forum/recent_discussions {limit 5}}]
return [render dashboard.jinja {} -widgets $plan]
```

```jinja
{% include "widgets.jinja" %}
<main>
  {{ widget("user/account_actions") }}
  {{ widget("forum/recent_discussions") }}
</main>
```

`widget collect` returns a Tcl dictionary with the Jinja template name `widgets/collection.jinja` and an ordered dictionary of requested instances. It validates names and properties using metadata and performs zero database reads. To render the collection in declaration order, use `render [dict get $plan template] {} -widgets $plan`, or include `widgets/collection.jinja` in a custom page.

Each argument is `{namespace/name ?properties? ?instance_name?}`. Use the widget name directly when it has no properties. At least one explicit selection is required. A repeated widget needs a distinct placement key, for example `{forum/recent_discussions {limit 5} sidebar}`. Use `{{ widget("sidebar") }}` for that placement. The same widget with the same properties shares its provider result across placements within a single render.

The renderer checks the current request's access before invoking a provider. An inaccessible widget contributes neither markup nor a layout slot. During rendering, `forum/recent_discussions` reads up to the requested number of published, visible topics in the current tenant with one projected SELECT. `user/account_actions` uses the signed-in member's account settings and session. The public `user/profile_card` requires a `user_id`.

## Grid and tabs

Include `widgets/grid.jinja` for a responsive grid or `widgets/tabs.jinja` for tabs. The layouts use the plan's authorized instance order. Use the optional typed map `widget_label_keys` to associate an instance with a label widget, such as `widgets_ui:recent_discussions`. Set `widget_tab_label_key` to the label widget for the tab list’s accessible name.

Register the stylesheet with `asset add widgets_css /_ttrek/widgets/widgets.css` and the module with `asset add widgets_js /_ttrek/widgets/widgets.js module`. The host resolves these paths for the current site. Declare the `drag-and-drop` asset bundle for an exported grid. The grid passes the resolved module URL through `data-drag-module`. The module enables a reorder grip on each panel in a grid of two or more panels, and arrow-key, Home and End navigation in the tabs. Without JavaScript, every section is readable.

Drag the grip to move a panel. With a keyboard, focus the grip and press Enter or Space, use the arrow keys to position the panel, then press Enter to save or Escape to cancel.

Moving a panel dispatches a bubbling `widgets:reorder` event with the instance keys in `event.detail.order`. The application owns persistence. Pass a saved list to the native renderer with `-order $keys`, or collect in the desired order. The renderer drops stale or inaccessible keys and appends new slots in declaration order.

## Register a native provider

```tcl
package require ttrek-web-widgets 0.2.0
set registry [::ttrek::web::widgets::Registry new [list ::ttrek::web::user::widget_access $accounts]]
$registry register ttrek-web-user $accounts -templates [dict get $accounts -templates]
$registry register ttrek-web-forum $forum -connection [dict get $forum -store -connection] \
    -templates [dict get $forum -templates]
```

Each registry belongs to one application. Register the prepared mounts, then destroy the registry when those mounts are released. A package with no widget declaration contributes zero entries. Two providers exporting the same qualified name cause registration to fail. The host supplies its trusted mounts, their connections, and any template overrides. In a hosted application the host discovers exports from the application's existing trusted mounts automatically.

Import `::ttrek::web::widgets::widget` and `::ttrek::web::widgets::render` into the page handler namespace. Bind the handler with `::ttrek::web::widgets::dispatch $registry $templates $responseCommand $handler`. The router appends `request context params`. The response command receives `status body contentType`. The dashboard example shows the complete mounting code. [Dashboard routes](examples/dashboard.tcl)

### Provider declaration

```json
"widgets": {
  "namespace": "forum",
  "elements": {
    "recent_discussions": {
      "template": "forum/recent-discussions.html.jinja",
      "properties": {"limit": {"type": "integer", "minimum": 1, "maximum": 20, "default": 5}},
      "query": ["::ttrek::web::forum::recent_discussions_query", {"bind": "config"}],
      "format": ["::ttrek::web::forum::recent_discussions_fields", {"bind": "config"}]
    }
  }
}
```

A widget supplies data in one of two ways. Choose `prepare` for provider logic that builds the template fields directly. Choose `query` and `format` together for a bounded database read.

| Callback | Arguments after any bound values | Returns |
| --- | --- | --- |
| `prepare` | `properties request context` | A dictionary of tjson typed fields. For example, `user/account_actions` looks up the signed-in member, determines which links to show, and supplies a CSRF token for sign-out. |
| `query` | `properties request context` | A `tpersist` SELECT statement with a row limit. For example, `blog/recent_posts` selects active posts for this blog, newest first. The registry executes it on the provider's registered connection. |
| `format` | `rows` | A dictionary of tjson typed fields. The blog formatter turns each row into a title, publication date and URL that uses the blog's mount prefix. |

In the declaration above, `{"bind": "config"}` passes the prepared mount as the callback's first argument. After the registry checks access, it invokes the chosen callbacks and passes their fields to the registered template as its own rendering context. The template path is relative to the provider's `templates/` directory. Each provider is responsible for filtering its reads to the data visible on its mount.

Property types are `string` and `integer`. Omit `default` to require a property. Use `access: {"signedIn": true}` or `access: {"permission": "forum.moderate"}` on a protected element. Public elements omit `access`. A registry's access command receives `rule request context` and returns a boolean. A registry created without an access command can render public elements.

## Try the dashboard

Run the example with Tcl 9.1, the package dependencies, `ttrek-web-adapters`, `ttrek-web-user 3.0.0`, `ttrek-web-forum 2.0.0` and their SQLite dependencies on the package path.

```sh
tclsh9.1 examples/serve.tcl 8080
```

Open `http://localhost:8080/dashboard`. The demo seeds a few discussions and keeps its SQLite database in memory. Register under `/members` and enter the verification code shown on the demo form. The dashboard and account page then show the same account controls.

The registry tests use a fixture provider. CTest also runs the dashboard integration tests when both example providers are installed.

```sh
cmake -S . -B build
ctest --test-dir build --output-on-failure
cmake --install build --prefix /path/to/prefix
```

## Browser assets

The `cdn.files` list in [app.json](app.json) registers the browser files under `assets/`. The host supplies the package URLs in `ttrek_cdn`. Standalone templates retain the original local routes. Register new imports and stylesheets with their sibling files and release a new package version when the bytes change.
