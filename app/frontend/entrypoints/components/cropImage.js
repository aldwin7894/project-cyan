import smartcrop from "smartcrop";

const CropImage = (imgSrc, divElement, width, height) => {
  return new Promise((resolve, reject) => {
    const div = document.getElementById(divElement);
    const showDiv = () => {
      setTimeout(() => {
        div.style.opacity = "1";
        resolve();
      }, 200);
    };

    if (!imgSrc) {
      showDiv();
      return;
    }

    /**
     * @type {HTMLCanvasElement}
     */
    const canvas = document.createElement("canvas");
    const ctx = canvas.getContext("2d");
    let image = new Image();
    image.crossOrigin = "anonymous";
    image.onerror = reject;
    image.onload = function () {
      canvas.width = image.width;
      canvas.height = image.height;
      ctx.drawImage(image, 0, 0, image.width, image.height);

      smartcrop
        .crop(canvas, {
          width,
          height,
          ruleOfThirds: false,
        })
        .then(crop => {
          canvas.width = width;
          canvas.height = height;

          const sx = Math.max(0, crop.topCrop.x);
          const sy = Math.max(0, crop.topCrop.y);
          const sWidth = Math.round(crop.topCrop.width);
          const sHeight = Math.round(crop.topCrop.height);

          ctx.drawImage(image, sx, sy, sWidth, sHeight, 0, 0, width, height);

          const url = canvas.toDataURL("image/png");
          div.style.background = `no-repeat center/cover url(${url})`;
          canvas.remove();
          image = null;
          showDiv();
        })
        .catch(reject);
    };

    image.src = imgSrc;
  });
};

const cropImage = () => ({
  async init() {
    const { cover, width, height } = this.$el.dataset;
    await CropImage(cover, this.$el.id, Number(width), Number(height));
  },
});
export default cropImage;
