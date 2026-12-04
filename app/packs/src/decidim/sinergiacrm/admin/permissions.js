import TomSelect from "tom-select/dist/cjs/tom-select.popular";

// The core permissions form toggles the "disabled" attribute, which TomSelect only reads on initialization
const syncDisabled = (input, select) => {
  if (input.disabled && !select.isDisabled) {
    select.disable();
  } else if (!input.disabled && select.isDisabled) {
    select.enable();
  }
};

const initMultiselect = (input, available) => {
  if (input.tomselect) {
    return;
  }

  const values = input.value.split(",").map((value) => value.trim()).filter(Boolean);
  // Saved ids that are no longer synchronized are kept with their raw value
  const unknown = values.filter((value) => !available.some((option) => option.value === value)).map((value) => ({ value, text: value }));

  const select = new TomSelect(input, {
    plugins: ["remove_button", "dropdown_input"],
    maxOptions: null,
    // TomSelect stores its own state in the option objects, so every select gets its own copies
    options: [...available.map((option) => ({ ...option })), ...unknown],
    items: values,
    onItemAdd() {
      this.setTextboxValue("");
      this.refreshOptions(false);
    }
  });

  new MutationObserver(() => syncDisabled(input, select)).observe(input, { attributes: true, attributeFilter: ["disabled"] });
  syncDisabled(input, select);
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
