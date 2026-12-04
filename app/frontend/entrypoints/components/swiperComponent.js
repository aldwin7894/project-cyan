import Swiper from "swiper";
import {
  Autoplay,
  Navigation,
  EffectFade,
  EffectCoverflow,
} from "swiper/modules";

Swiper.use([Autoplay, Navigation, EffectFade, EffectCoverflow]);

const swiperComponent = (options = {}) => ({
  swiper: null,

  init() {
    const target = this.$refs.container;
    if (!target) return;

    const config = {
      observer: true,
      observeParents: true,
      watchSlidesProgress: true,
      ...options,
    };

    // Automatically bind x-ref="prev" / x-ref="next" if present
    if (this.$refs.prev && this.$refs.next) {
      config.navigation = {
        disabledClass: "disabled",
        hiddenClass: "invisible",
        prevEl: this.$refs.prev,
        nextEl: this.$refs.next,
        ...(typeof options.navigation === "object" ? options.navigation : {}),
      };
    }

    // Automatically bind x-ref="pagination" if present
    if (this.$refs.pagination) {
      config.pagination = {
        el: this.$refs.pagination,
        clickable: true,
        ...(typeof options.pagination === "object" ? options.pagination : {}),
      };
    }

    this.swiper = new Swiper(target, config);
  },

  // Automatically called by Alpine when Turbo swaps or removes the frame
  destroy() {
    if (this.swiper) {
      // Pass (true, false) instead of (true, true) so Swiper doesn't strip inline
      // transform styles right before Turbo snapshots the page for its preview cache
      this.swiper.destroy(true, false);
      this.swiper = null;
    }
  },
});
export default swiperComponent;
