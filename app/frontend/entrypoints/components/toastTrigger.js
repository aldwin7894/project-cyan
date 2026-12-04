const toastTrigger = () => ({
  init() {
    const { message, type } = this.$el.dataset;
    this.$store.toasts.createToast(message, type || "error");
    this.$el.remove();
  },
});
export default toastTrigger;
