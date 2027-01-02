/* global Turbo */

import "iconify-icon";
import "@hotwired/turbo-rails";
import { Alpine } from "@alpinejs/csp";
import Tippy, { followCursor } from "tippy.js";
import cropImage from "./components/cropImage";
import favoritesChart from "./components/favoritesChart";
import swiperComponent from "./components/swiperComponent";
import tippyTooltip from "./components/tippyTooltip";
import tippyPopover from "./components/tippyPopover";
import toastTrigger from "./components/toastTrigger";
import toastItem from "./components/toastItem";

const fadeIn = id =>
  new Promise(resolve => {
    const element = document.getElementById(id);
    if (!element) return resolve();

    element.style.willChange = "opacity";
    element.classList.add("animate__fadeIn", "animate__animated");
    element.style.opacity = "";

    element.addEventListener(
      "animationend",
      event => {
        event.stopPropagation();
        element.classList.remove("animate__fadeIn", "animate__animated");
        element.style.willChange = "auto";
        resolve();
      },
      { once: true },
    );
  });

const fadeOut = id =>
  new Promise(resolve => {
    const element = document.getElementById(id);
    if (!element) return resolve();

    element.style.willChange = "opacity";
    element.classList.add("animate__fadeOut", "animate__animated");

    element.addEventListener(
      "animationend",
      event => {
        event.stopPropagation();
        element.style.opacity = "0";
        element.classList.remove("animate__fadeOut", "animate__animated");
        element.style.willChange = "auto";
        resolve();
      },
      { once: true },
    );
  });

const renderTurnstile = () => {
  if (
    !globalThis.turnstile ||
    typeof globalThis.turnstile.render !== "function"
  ) {
    return;
  }

  if (globalThis.turnstileWidgetId !== undefined) {
    globalThis.turnstile.remove(globalThis.turnstileWidgetId);
  }

  const turnstileElement = document.querySelector(".cf-turnstile");
  if (turnstileElement) {
    const siteKey = turnstileElement.dataset.sitekey;

    globalThis.turnstileWidgetId = globalThis.turnstile.render(
      turnstileElement,
      {
        sitekey: siteKey,
      },
    );
  }
};

const waitForImage = img => {
  if (img.complete && img.naturalWidth > 0) {
    return img.decode ? img.decode().catch(() => {}) : Promise.resolve();
  }

  return new Promise(resolve => {
    img.addEventListener("load", resolve, { once: true });
    img.addEventListener("error", resolve, { once: true });
  }).then(() => (img.decode ? img.decode().catch(() => {}) : undefined));
};

const waitForFrameImages = async (frame, newFrame, timeoutMs = 3000) => {
  if (!frame.dataset.waitForImages) return;

  const images = [...newFrame.querySelectorAll("img")];
  if (images.length === 0) return;

  const timeout = new Promise(resolve => setTimeout(resolve, timeoutMs));
  await Promise.race([Promise.allSettled(images.map(waitForImage)), timeout]);
};

// fade animations
window.addEventListener("load", () => {
  const loader = document.getElementById("loader");
  const main = document.getElementById("main");
  const footer = document.getElementById("footer");

  loader.classList.add("animate__animated", "animate__fadeOut");
  loader.addEventListener("animationend", () => {
    loader.classList.remove("animate__animated", "animate__fadeOut");
    loader.classList.add("hidden");
    main.classList.remove("hidden");
    footer.classList.remove("hidden");
    main.classList.add("animate__fadeIn", "animate__animated");
  });
});
document.addEventListener("turbo:before-frame-render", async event => {
  const frame = event.target;
  const id = frame.dataset.turboFrame || frame.id;

  event.preventDefault();

  await waitForFrameImages(frame, event.detail.newFrame);
  await fadeOut(id);
  event.detail.resume();

  if (id.includes("last_watched")) {
    frame.style.opacity = "";
    return;
  }

  await fadeIn(id);
});
document.addEventListener("turbo:before-stream-render", event => {
  const id = event.target.target;
  const element = event.target.templateElement.content.firstElementChild;
  if (
    event.target.action === "update" &&
    event.target.firstElementChild instanceof HTMLTemplateElement
  ) {
    event.preventDefault();

    fadeOut(id)
      .then(async () => {
        element.style.willChange = "opacity";
        element.classList.add("animate__fadeIn", "animate__animated");

        element.addEventListener(
          "animationend",
          ev => {
            ev.stopPropagation();
            element.classList.remove("animate__fadeOut", "animate__animated");
            element.style.willChange = "auto";
          },
          {
            once: true,
          },
        );

        event.target.performAction();
        renderTurnstile();
      })
      .catch(() => {});
  }
});
document.addEventListener("turbo:load", () => {
  renderTurnstile();
});
document.addEventListener("turbo:before-cache", () => {
  document.querySelectorAll("[x-data^='tippy']").forEach(el => {
    el._tippy?.hide();
  });
});

// FORCE PROGRSS BAR FOR TURBO
document.addEventListener("turbo:before-fetch-request", () => {
  Turbo.navigator.delegate.adapter.showProgressBar();
});
document.addEventListener("turbo:frame-render", () => {
  Turbo.navigator.delegate.adapter.progressBar.hide();
});
document.addEventListener("turbo:before-stream-render", () => {
  Turbo.navigator.delegate.adapter.progressBar.hide();
});

document.addEventListener("alpine:init", () => {
  Alpine.store("toasts", {
    counter: 0,
    list: [],
    init() {
      this.counter = 0;
      this.list = [];
    },
    createToast(message, type = "info") {
      const index = this.list.length;
      let totalVisible = this.list.filter(toast => toast.visible).length + 1;

      this.list.push({
        id: this.counter++,
        message,
        type,
        visible: true,
      });
      setTimeout(() => {
        this.destroyToast(index);
      }, 5000 * totalVisible);
    },
    destroyToast(index) {
      this.list[index].visible = false;
    },
  });

  Alpine.data("toastItem", toastItem);
  Alpine.data("toastTrigger", toastTrigger);
  Alpine.data("tippyPopover", tippyPopover({ Tippy }));
  Alpine.data("tippyTooltip", tippyTooltip({ Tippy, followCursor }));
  Alpine.data("swiperComponent", swiperComponent);
  Alpine.data("favoritesChart", favoritesChart);
  Alpine.data("cropImage", cropImage);
});

Object.assign(globalThis, {
  Alpine,
});
Alpine.start();
