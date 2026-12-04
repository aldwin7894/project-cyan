const tippyPopover =
  ({ Tippy }) =>
  () => ({
    instance: null,
    init() {
      this.instance = Tippy(this.$el, {
        theme: "light",
        trigger: "click",
        animation: "shift-away-subtle",
        placement: "bottom",
        interactive: true,
        content: reference => {
          const template = document.getElementById(
            reference.dataset.tippyTemplate,
          );
          return template ? template.innerHTML : "";
        },
        allowHTML: true,
      });
    },
    destroy() {
      this.instance?.destroy();
    },
  });
export default tippyPopover;
