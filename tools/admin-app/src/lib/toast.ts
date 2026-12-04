export type ToastType = "success" | "error" | "info";

export function showToast(message: string, type: ToastType = "info") {
  const container = document.getElementById("toast-container");
  if (!container) return;

  const el = document.createElement("div");
  el.className = `toast toast-${type}`;
  el.textContent = message;
  container.appendChild(el);

  window.setTimeout(() => el.remove(), 5000);
}
