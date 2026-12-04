const tippyTooltip =
  ({ Tippy, followCursor }) =>
  () => ({
    instance: null,
    init() {
      this.instance = Tippy(this.$el, {
        theme: "light",
        placement: "top",
        followCursor: "horizontal",
        animation: "perspective-subtle",
        plugins: [followCursor],
        allowHTML: true,
      });
    },
    destroy() {
      this.instance?.destroy();
    },
  });
export default tippyTooltip;
