for (const grid of document.querySelectorAll("[data-widget-grid]")) {
  const panels = Array.from(grid.children).filter(panel => panel.hasAttribute("data-widget-key"));
  const byKey = new Map(panels.map(panel => [panel.dataset.widgetKey, panel]));
  const storageKey = grid.dataset.orderScope;
  function apply(order, announce) {
    order.forEach((key, index) => {
      const panel = byKey.get(key);
      const next = grid.children[index];
      if (panel !== next) {
        if (grid.moveBefore) grid.moveBefore(panel, next);
        else grid.insertBefore(panel, next);
      }
      panel.querySelector(":scope > header .widget-grip").hidden = order.length < 2;
    });
    if (announce) {
      if (storageKey) {
        try { localStorage.setItem(storageKey, JSON.stringify(order)); } catch {}
      }
      grid.dispatchEvent(new CustomEvent("widgets:reorder", { bubbles: true, detail: { order } }));
    }
  }

  let saved = [];
  if (storageKey) {
    try {
      const value = JSON.parse(localStorage.getItem(storageKey));
      if (Array.isArray(value)) saved = value.filter(key => byKey.has(key));
    } catch {}
  }
  apply([...new Set([...saved, ...byKey.keys()])], false);

  const currentOrder = () => Array.from(grid.children, el => el.dataset.widgetKey);
  const status = grid.nextElementSibling;
  let editing;
  function finish(save) {
    if (!editing) return;
    const { grip, original } = editing;
    editing = null;
    grip.setAttribute("aria-pressed", "false");
    const order = currentOrder();
    if (save && order.some((key, index) => key !== original[index])) apply(order, true);
    if (!save) apply(original, false);
    status.textContent = "";
  }
  for (const panel of panels) {
    const grip = panel.querySelector(":scope > header .widget-grip");
    grip.addEventListener("click", () => {
      const wasEditing = editing?.grip === grip;
      finish(true);
      if (wasEditing) return;
      editing = { grip, original: currentOrder() };
      grip.setAttribute("aria-pressed", "true");
      status.textContent = grid.dataset.reorderHelp;
    });
    grip.addEventListener("keydown", event => {
      if (editing?.grip !== grip) return;
      if (event.key === "Escape") {
        event.preventDefault();
        finish(false);
        grip.focus();
        return;
      }
      const offsets = { ArrowLeft: -1, ArrowUp: -1, ArrowRight: 1, ArrowDown: 1 };
      if (!Object.hasOwn(offsets, event.key)) return;
      event.preventDefault();
      const order = currentOrder();
      const index = order.indexOf(panel.dataset.widgetKey);
      const target = index + offsets[event.key];
      if (target < 0 || target >= order.length) return;
      order.splice(index, 1);
      order.splice(target, 0, panel.dataset.widgetKey);
      apply(order, false);
      grip.focus();
      status.textContent = grid.dataset.position.replace("%position%", target + 1).replace("%count%", order.length);
    });
  }
  grid.addEventListener("focusout", () => queueMicrotask(() => {
    if (editing && editing.grip !== document.activeElement) finish(true);
  }));
  const dragModule = grid.dataset.dragModule;
  if (dragModule && panels.length > 1) {
    import(dragModule).then(({ setupDropLists }) => {
      setupDropLists([grid], ({ order }) => {
        finish(false);
        apply(order, true);
      });
    });
  }
}

document.querySelectorAll("[data-widget-tabs]").forEach((group, groupIndex) => {
  const list = group.querySelector(":scope > [role=tablist]");
  const tabs = Array.from(list.children);
  const panels = group.querySelectorAll(":scope > [data-widget-key]");
  const select = index => tabs.forEach((tab, i) => {
    tab.setAttribute("aria-selected", String(i === index));
    tab.tabIndex = i === index ? 0 : -1;
    panels[i].hidden = i !== index;
  });
  tabs.forEach((tab, i) => {
    const id = "widget-tabs-" + groupIndex + "-" + i;
    tab.id = id;
    tab.setAttribute("aria-controls", id + "-panel");
    panels[i].id = id + "-panel";
    panels[i].setAttribute("role", "tabpanel");
    panels[i].setAttribute("aria-labelledby", id);
    panels[i].tabIndex = 0;
    tab.addEventListener("click", () => select(i));
    tab.addEventListener("keydown", event => {
      const targets = {Home: 0, End: tabs.length - 1, ArrowLeft: (i + tabs.length - 1) % tabs.length, ArrowRight: (i + 1) % tabs.length};
      if (!Object.hasOwn(targets, event.key)) return;
      event.preventDefault();
      select(targets[event.key]);
      tabs[targets[event.key]].focus();
    });
  });
  select(0);
  list.hidden = tabs.length === 0;
});
