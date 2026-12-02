import TomSelect from "tom-select/dist/cjs/tom-select.popular";

// The core permissions form toggles the "disabled" attribute of the options when
// a handler is checked, but TomSelect only reads it on initialization.
const syncDisabled = (input) => {
  const { tomselect } = input;

  if (input.disabled && !tomselect.isDisabled) {
    tomselect.disable();
  } else if (!input.disabled && tomselect.isDisabled) {
    tomselect.enable();
  }
};

const initMultiselect = (input, available) => {
  if (input.tomselect) {
    return;
  }

  const values = input.value.split(",").map((value) => value.trim()).filter(Boolean);
  // Saved ids that are no longer synchronized are kept with their raw value
  const unknown = values.filter((value) => !available.some((option) => option.id === value)).map((value) => ({ id: value, text: value }));

  new TomSelect(input, { // eslint-disable-line no-new
    plugins: ["remove_button", "dropdown_input"],
    valueField: "id",
    labelField: "text",
    searchField: "text",
    create: false,
    maxOptions: null,
    // TomSelect stores its own state in the option objects, so every select gets its own copies
    options: [...available.map((option) => ({ ...option })), ...unknown],
    items: values,
    onItemAdd() {
      this.setTextboxValue("");
      this.refreshOptions(false);
    }
  });

  new MutationObserver(() => syncDisabled(input)).observe(input, { attributes: true, attributeFilter: ["disabled"] });
  syncDisabled(input);
};

document.addEventListener("turbo:load", () => {
  const container = document.getElementById("sinergiacrm-permissions-options");
  if (!container) {
    return;
  }

  const projects = JSON.parse(container.dataset.projects);
  const relationshipTypes = JSON.parse(container.dataset.relationshipTypes);

  document.querySelectorAll("input[name$='[authorization_handlers_options][sinergiacrm_projects][projects]']").forEach((input) => initMultiselect(input, projects));
  document.querySelectorAll("input[name$='[authorization_handlers_options][sinergiacrm_relationship_types][relationship_types]']").forEach((input) => initMultiselect(input, relationshipTypes));
});
