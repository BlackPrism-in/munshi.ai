/* /get: where the "Get Munshi" button in a reminder lands.
   Keeps the inviting shop's ref, then sends Android phones to the Play Store and iPhones to the App Store
   once those links are set on the server (PLAY_STORE_URL, APP_STORE_URL); until then, the web app. */
(() => {
  const ref = (new URLSearchParams(location.search).get("ref") || "").replace(/[^\w-]/g, "").slice(0, 32);
  try { if (ref) localStorage.setItem("munshi.ref", ref); } catch { /* private mode */ }
  const ua = navigator.userAgent;
  const android = /Android/i.test(ua), ios = /iPhone|iPad|iPod/i.test(ua);
  const web = document.getElementById("get-web");
  web.href = ref ? `./?ref=${encodeURIComponent(ref)}` : "./";

  fetch("api/config").then((r) => r.json()).then((c) => {
    // Play keeps the referrer through the install (read by the app with the Install Referrer API)
    const play = c.play_url ? `${c.play_url}${c.play_url.includes("?") ? "&" : "?"}referrer=${encodeURIComponent(`utm_source=whatsapp&utm_medium=reminder&utm_content=${ref}`)}` : "";
    const store = c.app_store_url || "";
    const a = document.getElementById("get-android"), i = document.getElementById("get-ios");
    if (play) { a.href = play; a.hidden = ios; }
    if (store) { i.href = store; i.hidden = android; }
    if (android && play) location.replace(play);
    else if (ios && store) location.replace(store);
  }).catch(() => { /* offline: the browser button still works */ });
})();
