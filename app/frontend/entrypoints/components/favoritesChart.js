import { Chart, PieController, ArcElement, Tooltip } from "chart.js";

Chart.register(PieController, ArcElement, Tooltip);

const favoritesChart = () => ({
  chart: null,
  init() {
    const canvas = this.$refs.canvas;
    const ctx = canvas.getContext("2d");
    const data = JSON.parse(canvas.dataset.chart);
    const borderColor = canvas.dataset.borderColor || "#ffffff";

    this.chart = new Chart(ctx, {
      type: "pie",
      options: {
        responsive: true,
        rotation: -90,
        layout: {
          padding: 20,
        },
        plugins: {
          legend: {
            display: false,
          },
        },
        elements: {
          arc: {
            borderWidth: 4,
            borderColor,
          },
        },
      },
      data,
      plugins: [],
    });
  },
  destroy() {
    if (this.chart) {
      this.chart.destroy();
    }
  },
});
export default favoritesChart;
