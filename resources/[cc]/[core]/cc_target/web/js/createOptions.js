import { fetchNui } from "./fetchNui.js";

const optionsWrapper = document.getElementById("options-wrapper");

function onClick() {
  // when nuifocus is disabled after a click, the hover event is never released
  this.style.pointerEvents = "none";

  fetchNui("select", [this.targetType, this.targetId, this.zoneId]);

  setTimeout(() => (this.style.pointerEvents = "auto"), 100);
}

export function createOptions(type, data, id, zoneId) {
  if (data.hide) return;

  const option = document.createElement("div");
  const icon = document.createElement("i");
  const label = document.createElement("p");

  icon.className = `fa-fw ${data.icon || ""} option-icon`;

  if (data.iconColor) icon.style.setProperty("color", data.iconColor, "important");

  // textContent on purpose: option labels are never parsed as HTML
  label.className = "option-label";
  label.textContent = data.label ?? "";

  option.className = "option-container";
  option.targetType = type;
  option.targetId = id;
  option.zoneId = zoneId;
  option.append(icon, label);
  option.addEventListener("click", onClick);

  optionsWrapper.appendChild(option);
}
