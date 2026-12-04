import DOMPurify from "dompurify";

const toastItem = () => ({
  init() {
    this.$refs.message.innerHTML = DOMPurify.sanitize(this.toast.message, {
      ALLOWED_TAGS: ["strong", "b", "em", "i", "br", "a", "span"],
      ALLOWED_ATTR: ["href", "target", "rel", "class"],
    });
  },
  get isInfo() {
    return this.toast.type === "info";
  },
  get isSuccess() {
    return this.toast.type === "success";
  },
  get isWarning() {
    return this.toast.type === "warning";
  },
  get isError() {
    return this.toast.type === "error";
  },
  get gradientClass() {
    const gradients = {
      info: "from-blue-500 to-blue-600",
      success: "from-green-500 to-green-600",
      warning: "from-yellow-400 to-yellow-500",
      error: "from-red-500 to-pink-500",
    };
    return gradients[this.toast.type] || gradients.info;
  },
  dismiss() {
    this.$store.toasts.destroyToast(this.index);
  },
});
export default toastItem;
