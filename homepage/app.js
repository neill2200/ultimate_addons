/* Renders the page from data.js. No addon content belongs in this file. */
(function () {
  "use strict";
  var SITE = window.SITE;
  var $ = function (id) { return document.getElementById(id); };
  var addon, tab = "overview", index = 0;

  // Small DOM helper: el("a", {class: "btn", href: "#"}, "text", child)
  function el(tag, attrs) {
    var node = document.createElement(tag);
    for (var key in attrs) if (attrs[key] != null) node.setAttribute(key, attrs[key]);
    for (var i = 2; i < arguments.length; i++) {
      var child = arguments[i];
      if (child != null) node.append(child);
    }
    return node;
  }
  function external(url, attrs) {
    attrs.href = url; attrs.target = "_blank"; attrs.rel = "noopener";
    return attrs;
  }
  function versionLine(a) {
    var line = el("small", {}, "v" + a.version);
    if (a.beta) line.append(el("span", { class: "beta" }, "Beta"));
    return line;
  }

  /* ---------- cards ---------- */
  SITE.addons.forEach(function (a) {
    $("cards").append(el("li", {},
      el("a", { class: "card", href: "#" + a.id, "data-id": a.id, style: a.color ? "--name:" + a.color : "" },
        el("img", { src: a.logo, alt: a.name + " logo", width: 52, height: 52 }),
        el("span", {}, el("b", {}, a.name), versionLine(a)))));
  });

  /* ---------- images ---------- */
  function picture(slide, sizes, lazy) {
    var img = el("img", { alt: slide.alt, loading: lazy ? "lazy" : "eager", decoding: "async" });
    if (slide.small) {
      img.sizes = sizes;
      img.srcset = slide.small + " 800w, " + slide.src + " 1600w";
    }
    img.src = slide.src;
    return img;
  }

  /* ---------- slider ---------- */
  function buildSlider() {
    var slides = addon.slides, track = $("track"), dots = $("dots");
    track.textContent = ""; dots.textContent = "";
    index = 0;
    if (!slides.length) {
      track.append(el("div", { class: "slide placeholder" },
        el("img", { src: addon.logo, alt: addon.name + " logo" }),
        el("p", {}, "Screenshots coming soon")));
    }
    slides.forEach(function (slide, i) {
      var button = el("button", { type: "button", class: "slide", "aria-label": "Enlarge: " + slide.alt },
        picture(slide, "(max-width: 600px) 95vw, 600px", i > 0));
      button.addEventListener("click", function () { if (!swiped) openLightbox(i); });
      track.append(button);
      if (slides.length > 1) {
        var dot = el("button", { type: "button", class: "dot", "aria-label": "Screenshot " + (i + 1) + " of " + slides.length });
        dot.addEventListener("click", function () { show(i); });
        dots.append(dot);
      }
    });
    $("prev").hidden = $("next").hidden = slides.length < 2;
    show(0, true);
  }
  function show(i, instant) {
    var count = addon.slides.length;
    index = count ? (i + count) % count : 0;
    var track = $("track");
    if (instant) track.style.transition = "none";
    track.style.transform = "translateX(" + (-100 * index) + "%)";
    if (instant) { track.offsetWidth; track.style.transition = ""; }
    // Off-screen slides must not be reachable with Tab.
    Array.prototype.forEach.call(track.children, function (node, n) { node.inert = n !== index; });
    Array.prototype.forEach.call($("dots").children, function (node, n) { node.setAttribute("aria-current", n === index); });
    $("slide-status").textContent = count ? "Screenshot " + (index + 1) + " of " + count + ": " + addon.slides[index].alt : "Screenshots coming soon";
  }
  $("prev").addEventListener("click", function () { show(index - 1); });
  $("next").addEventListener("click", function () { show(index + 1); });
  $("slider").addEventListener("keydown", function (e) {
    if (e.key !== "ArrowLeft" && e.key !== "ArrowRight") return;
    e.preventDefault();
    var onSlide = e.target.classList.contains("slide");
    show(index + (e.key === "ArrowLeft" ? -1 : 1));
    if (onSlide) $("track").children[index].focus({ preventScroll: true });
    // Focusing can scroll the clipped stage; keep it at the start.
    $("track").parentNode.scrollLeft = 0;
  });

  // Swipe
  var startX = null, startY = 0, swiped = false;
  var stage = $("track").parentNode;
  stage.addEventListener("pointerdown", function (e) { startX = e.clientX; startY = e.clientY; swiped = false; });
  stage.addEventListener("pointerup", function (e) {
    if (startX === null) return;
    var dx = e.clientX - startX, dy = e.clientY - startY;
    startX = null;
    if (Math.abs(dx) > 40 && Math.abs(dx) > Math.abs(dy)) { swiped = true; show(index + (dx < 0 ? 1 : -1)); }
  });
  stage.addEventListener("pointercancel", function () { startX = null; });
  stage.addEventListener("dragstart", function (e) { e.preventDefault(); });

  /* ---------- lightbox ---------- */
  var box = $("lightbox");
  function fill() {
    var slide = addon.slides[index];
    $("lb-img").src = slide.src;
    $("lb-img").alt = slide.alt;
    $("lb-caption").textContent = slide.alt + " (" + (index + 1) + " of " + addon.slides.length + ")";
    $("lb-prev").hidden = $("lb-next").hidden = addon.slides.length < 2;
    var strip = $("lb-thumbs");
    Array.prototype.forEach.call(strip.children, function (node, n) { node.setAttribute("aria-current", n === index); });
    var thumb = strip.children[index];
    if (thumb) strip.scrollLeft = thumb.offsetLeft - strip.offsetLeft - (strip.clientWidth - thumb.clientWidth) / 2;
  }
  function buildThumbs() {
    var strip = $("lb-thumbs");
    strip.textContent = "";
    strip.hidden = addon.slides.length < 2;
    addon.slides.forEach(function (slide, i) {
      var button = el("button", { type: "button", "aria-label": "Screenshot " + (i + 1) + ": " + slide.alt },
        el("img", { src: slide.small || slide.src, alt: "", loading: "lazy" }));
      button.addEventListener("click", function () { show(i, true); fill(); });
      strip.append(button);
    });
  }
  function openLightbox(i) { buildThumbs(); show(i, true); box.showModal(); fill(); }
  function step(d) { show(index + d, true); fill(); }
  $("lb-prev").addEventListener("click", function () { step(-1); });
  $("lb-next").addEventListener("click", function () { step(1); });
  $("lb-close").addEventListener("click", function () { box.close(); });
  // Swipe in the large viewer
  var fromX = null, fromY = 0;
  var large = $("lb-img").parentNode;
  large.addEventListener("pointerdown", function (e) { if (!e.target.closest("button")) { fromX = e.clientX; fromY = e.clientY; } });
  large.addEventListener("pointerup", function (e) {
    if (fromX === null) return;
    var dx = e.clientX - fromX, dy = e.clientY - fromY;
    fromX = null;
    if (addon.slides.length > 1 && Math.abs(dx) > 40 && Math.abs(dx) > Math.abs(dy)) step(dx < 0 ? 1 : -1);
  });
  large.addEventListener("pointercancel", function () { fromX = null; });
  large.addEventListener("dragstart", function (e) { e.preventDefault(); });
  box.addEventListener("keydown", function (e) {
    if (e.key === "ArrowLeft") step(-1);
    if (e.key === "ArrowRight") step(1);
  });

  /* ---------- tabs ---------- */
  function heading(text) { return el("h3", { class: "heading" }, text); }
  function list(items, cls) {
    var ul = el("ul", { class: cls });
    items.forEach(function (item) { ul.append(el("li", {}, item)); });
    return ul;
  }
  var views = {
    overview: function (panel) {
      addon.description.forEach(function (text) { panel.append(el("p", {}, text)); });
      panel.append(heading("Requirements"), list(addon.requirements, "bullets"),
        heading("Slash command"), el("p", { class: "center" }, el("code", { class: "command" }, addon.command)));
      if (addon.credits) panel.append(heading("Credits"), list(addon.credits, "bullets credits"));
    },
    features: function (panel) {
      var ul = el("ul", { class: "features" });
      addon.features.forEach(function (f) { ul.append(el("li", {}, el("h3", {}, f[0]), el("p", {}, f[1]))); });
      if (addon.featuresTitle) panel.append(heading(addon.featuresTitle));
      panel.append(ul);
    },
    gallery: function (panel) {
      if (!addon.slides.length) { panel.append(el("p", { class: "center" }, "Screenshots coming soon")); return; }
      var ul = el("ul", { class: "gallery" });
      addon.slides.forEach(function (slide, i) {
        var button = el("button", { type: "button", "aria-label": "Enlarge: " + slide.alt }, picture(slide, "300px", true));
        button.addEventListener("click", function () { openLightbox(i); });
        ul.append(el("li", {}, button));
      });
      panel.append(ul);
    }
  };
  var tabs = Array.prototype.slice.call($("tabs").children);
  function selectTab(name) {
    tab = name;
    tabs.forEach(function (t) {
      var on = t.dataset.tab === name;
      t.setAttribute("aria-selected", on);
      t.tabIndex = on ? 0 : -1;
    });
    var panel = $("tabpanel");
    panel.textContent = "";
    panel.scrollTop = 0;
    panel.setAttribute("aria-labelledby", "tab-" + name);
    views[name](panel);
  }
  tabs.forEach(function (t, i) {
    t.addEventListener("click", function () { selectTab(t.dataset.tab); });
    t.addEventListener("keydown", function (e) {
      var next = { ArrowRight: i + 1, ArrowLeft: i - 1, Home: 0, End: tabs.length - 1 }[e.key];
      if (next === undefined) return;
      e.preventDefault();
      var target = tabs[(next + tabs.length) % tabs.length];
      selectTab(target.dataset.tab);
      target.focus();
    });
  });

  /* ---------- routing by #hash ---------- */
  function route() {
    var hash = location.hash.slice(1);
    if (hash === "view") return; // skip link
    var next = SITE.addons.filter(function (a) { return a.id === hash; })[0] || SITE.addons[0];
    if (next === addon) return;
    addon = next;
    if (box.open) box.close();
    document.querySelectorAll(".card").forEach(function (card) {
      if (card.dataset.id === addon.id) {
        card.setAttribute("aria-current", "page");
        var strip = $("cards"), a = card.getBoundingClientRect(), b = strip.getBoundingClientRect();
        if (a.left < b.left || a.right > b.right) strip.scrollLeft += a.left - b.left - 4;
      } else card.removeAttribute("aria-current");
    });
    $("addon-name").textContent = addon.name;
    if (addon.beta) $("addon-name").append(el("span", { class: "beta" }, "Beta"));
    $("curseforge").href = addon.curseforge;
    buildSlider();
    selectTab("overview");
  }

  /* ---------- footer ---------- */
  // 24x24 icon paths; anything unknown gets the link icon.
  var ICONS = {
    link: "M10.6 13.4a1 1 0 0 1 0-1.4l3.4-3.4a1 1 0 1 1 1.4 1.4L12 13.4a1 1 0 0 1-1.4 0zM7 21a4 4 0 0 1-2.8-6.8l3-3 1.4 1.4-3 3a2 2 0 0 0 2.8 2.8l3-3 1.4 1.4-3 3A4 4 0 0 1 7 21zm9.8-8.2-1.4-1.4 3-3a2 2 0 0 0-2.8-2.8l-3 3-1.4-1.4 3-3a4 4 0 0 1 5.6 5.6z"
  };
  if (SITE.socials.length) {
    SITE.socials.forEach(function (s) {
      var svg = document.createElementNS("http://www.w3.org/2000/svg", "svg");
      svg.setAttribute("viewBox", "0 0 24 24");
      svg.setAttribute("aria-hidden", "true");
      var path = document.createElementNS("http://www.w3.org/2000/svg", "path");
      path.setAttribute("d", ICONS[s.name.toLowerCase()] || ICONS.link);
      svg.append(path);
      $("socials").append(el("li", {}, el("a", external(s.url, { "aria-label": s.name, title: s.name }), svg)));
    });
    $("socials").hidden = false;
  }
  $("all-projects").href = SITE.allProjects;

  window.addEventListener("hashchange", route);
  route();
})();
