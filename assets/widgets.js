// The DOM order is also the reading and keyboard order.
for (const grid of document.querySelectorAll("[data-widget-grid]")) {
  const panels = () => Array.from(grid.children).filter(panel => panel.hasAttribute("data-widget-key"));
  const move = (panel, index) => {
    const others = panels().filter(item => item !== panel);
    grid.insertBefore(panel, others[index] || null);
    update();
    grid.dispatchEvent(new CustomEvent("widgets:reorder", {
      bubbles: true, detail: {order: panels().map(item => item.dataset.widgetKey)}
    }));
  };
  const update = () => panels().forEach((panel, i, all) => {
    const controls = panel.querySelector(".widget-moves");
    controls.hidden = all.length < 2;
    controls.querySelector('[data-widget-move="-1"]').disabled = i === 0;
    controls.querySelector('[data-widget-move="1"]').disabled = i === all.length - 1;
  });
  let dragged = null;
  for (const panel of panels()) {
    const controls = panel.querySelector(".widget-moves");
    controls.draggable = true;
    controls.addEventListener("dragstart", event => {
      dragged = panel;
      event.dataTransfer.effectAllowed = "move";
      event.dataTransfer.setData("text/plain", panel.dataset.widgetKey);
    });
    controls.addEventListener("dragend", () => { dragged = null; });
    panel.addEventListener("dragover", event => { if (dragged) event.preventDefault(); });
    panel.addEventListener("drop", event => {
      if (!dragged || dragged === panel) return;
      event.preventDefault();
      move(dragged, panels().indexOf(panel));
      dragged = null;
    });
    controls.addEventListener("click", event => {
      const button = event.target.closest("[data-widget-move]");
      if (!button || button.disabled) return;
      move(panel, panels().indexOf(panel) + Number(button.dataset.widgetMove));
      (button.disabled ? controls.querySelector("button:enabled") : button)?.focus();
    });
  }
  update();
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
