// Mockup helper only: light and dark switch. Not part of the app.
(function () {
  var root = document.documentElement;
  var button = document.getElementById("theme");
  var saved = null;
  try { saved = localStorage.getItem("dothear-theme"); } catch (e) {}
  if (saved) root.dataset.theme = saved;

  function isDark() {
    if (root.dataset.theme) return root.dataset.theme === "dark";
    return window.matchMedia("(prefers-color-scheme: dark)").matches;
  }
  function label() { button.textContent = isDark() ? "Show light" : "Show dark"; }

  button.addEventListener("click", function () {
    var next = isDark() ? "light" : "dark";
    root.dataset.theme = next;
    try { localStorage.setItem("dothear-theme", next); } catch (e) {}
    label();
  });
  label();
})();
