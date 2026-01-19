const { dia, shapes, util, ui } = joint;

const paperContainerEl = document.getElementById("paper-container");
const toolbarContainerEl = document.getElementById("toolbar-container");

// Custom view flags
const POWER_FLAG = "POWER";
const LIGHT_FLAG = "LIGHT";
const FLOW_FLAG = "FLOW";
const OPEN_FLAG = "OPEN";
const SELECTED_FLAG = "SELECTED";

// Constants
const LIQUID_COLOR = "#0EAD69";
const MAX_LIQUID_COLOR = "#ED2637";
const MIN_LIQUID_COLOR = "#FFD23F";
const START_LIQUID = 70;
const PRESSURE_COLOR = "#1446A0";
const MAX_PRESSURE_COLOR = "#ED2637";
const SELECT_COLOR = "#00BFFF";

const TEXT_COLOR = "#ffffffff";

document.documentElement.style.setProperty("--liquid-color", LIQUID_COLOR);

// Pump metrics
const r = 30;
const d = 10;
const l = (3 * r) / 4;
const step = 20;

class Pump extends dia.Element {
  defaults() {
    return {
      ...super.defaults,
      type: "Pump",
      size: {
        width: 100,
        height: 100,
      },
      power: 0,
      attrs: {
        root: {
          magnetSelector: "body",
        },
        body: {
          rx: "calc(w / 2)",
          ry: "calc(h / 2)",
          cx: "calc(w / 2)",
          cy: "calc(h / 2)",
          stroke: "gray",
          strokeWidth: 2,
          fill: "lightgray",
        },
        label: {
          text: "Pump",
          textAnchor: "middle",
          textVerticalAnchor: "top",
          x: "calc(0.5*w)",
          y: "calc(h+10)",
          fontSize: 14,
          fontFamily: "sans-serif",
          fill: TEXT_COLOR,
        },
        rotorGroup: {
          transform: "translate(calc(w/2),calc(h/2))",
          event: "element:power:click",
          cursor: "pointer",
        },
        rotorFrame: {
          r: 40,
          fill: "#eee",
          stroke: "#666",
          strokeWidth: 2,
        },
        rotorBackground: {
          r: 34,
          fill: "#777",
          stroke: "#222",
          strokeWidth: 1,
          style: {
            transition: "fill 0.5s ease-in-out",
          },
        },
        rotor: {
          d: `M 0 0 V ${r} l ${-d} ${-l} Z M 0 0 V ${-r} l ${d} ${l} Z M 0 0 H ${r} l ${-l} ${d} Z M 0 0 H ${-r} l ${l} ${-d} Z`,
          stroke: "#222",
          strokeWidth: 3,
          fill: "#bbb",
        },
      },
      ports: {
        groups: {
          pipes: {
            position: {
              name: "line",
              args: {
                start: { x: "calc(w / 2)", y: "calc(h)" },
                end: { x: "calc(w / 2)", y: 0 },
              },
            },
            markup: util.svg`
                            <rect @selector="pipeBody" />
                            <rect @selector="pipeEnd" />
                        `,
            size: { width: 80, height: 30 },
            attrs: {
              portRoot: {
                magnetSelector: "pipeEnd",
              },
              pipeBody: {
                width: "calc(w)",
                height: "calc(h)",
                y: "calc(h / -2)",
                fill: {
                  type: "linearGradient",
                  stops: [
                    { offset: "0%", color: "gray" },
                    { offset: "30%", color: "white" },
                    { offset: "70%", color: "white" },
                    { offset: "100%", color: "gray" },
                  ],
                  attrs: {
                    x1: "0%",
                    y1: "0%",
                    x2: "0%",
                    y2: "100%",
                  },
                },
              },
              pipeEnd: {
                width: 10,
                height: "calc(h+6)",
                y: "calc(h / -2 - 3)",
                stroke: "gray",
                strokeWidth: 3,
                fill: "white",
              },
            },
          },
        },
        items: [
          {
            id: "left",
            group: "pipes",
            z: 1,
            attrs: {
              pipeBody: {
                x: "calc(-1 * w)",
              },
              pipeEnd: {
                x: "calc(-1 * w)",
              },
            },
          },
          {
            id: "right",
            group: "pipes",
            z: 0,
            attrs: {
              pipeEnd: {
                x: "calc(w - 10)",
              },
            },
          },
        ],
      },
    };
  }

  preinitialize() {
    this.markup = util.svg/* xml */ `
            <ellipse @selector="body" />
            <g @selector="rotorGroup">
                <circle @selector="rotorFrame" />
                <circle @selector="rotorBackground" />
                <path @selector="rotor" />
            </g>
            <text @selector="label" />
        `;
  }

  get power() {
    return this.get("power") || 0;
  }

  set power(value) {
    this.set("power", value);
  }
}

const PumpView = dia.ElementView.extend({
  presentationAttributes: dia.ElementView.addPresentationAttributes({
    power: [POWER_FLAG],
  }),

  initFlag: [dia.ElementView.Flags.RENDER, POWER_FLAG],

  powerAnimation: null,

  confirmUpdate(...args) {
    let flags = dia.ElementView.prototype.confirmUpdate.call(this, ...args);
    if (this.hasFlag(flags, POWER_FLAG)) {
      this.togglePower();
      flags = this.removeFlag(flags, POWER_FLAG);
    }
    return flags;
  },

  getSpinAnimation() {
    let { spinAnimation } = this;
    if (spinAnimation) return spinAnimation;
    const [rotorEl] = this.findBySelector("rotor");
    const keyframes = { transform: ["rotate(0deg)", "rotate(360deg)"] };
    spinAnimation = rotorEl.animate(keyframes, {
      fill: "forwards",
      duration: 1000,
      iterations: Infinity,
    });
    this.spinAnimation = spinAnimation;
    return spinAnimation;
  },

  togglePower() {
    const { model } = this;
    this.getSpinAnimation().playbackRate = model.power;
  },
});

class ControlValve extends dia.Element {
  defaults() {
    return {
      ...super.defaults,
      type: "ControlValve",
      size: {
        width: 60,
        height: 60,
      },
      open: 1,
      isSelected: false,
      attrs: {
        root: {
          magnetSelector: "body",
        },
        body: {
          rx: "calc(w / 2)",
          ry: "calc(h / 2)",
          cx: "calc(w / 2)",
          cy: "calc(h / 2)",
          stroke: "gray",
          strokeWidth: 2,
          fill: {
            type: "radialGradient",
            stops: [
              { offset: "80%", color: "white" },
              { offset: "100%", color: "gray" },
            ],
          },
        },
        liquid: {
          d: "M calc(w / 2 + 12) calc(h / 2) h -24",
          stroke: LIQUID_COLOR,
          strokeWidth: 24,
          strokeDasharray: "3,1",
        },
        cover: {
          x: "calc(w / 2 - 12)",
          y: "calc(h / 2 - 12)",
          width: 24,
          height: 24,
          stroke: "#333",
          strokeWidth: 2,
          fill: "#fff",
        },
        coverFrame: {
          x: "calc(w / 2 - 15)",
          y: "calc(h / 2 - 15)",
          width: 30,
          height: 30,
          stroke: "#777",
          strokeWidth: 2,
          fill: "none",
          rx: 1,
          ry: 1,
        },
        stem: {
          width: 10,
          height: 30,
          x: "calc(w / 2 - 5)",
          y: -30,
          stroke: "#333",
          strokeWidth: 2,
          fill: "#555",
        },
        control: {
          d: "M 0 0 C 0 -30 60 -30 60 0 Z",
          transform: "translate(calc(w / 2 - 30), -20)",
          stroke: "#333",
          strokeWidth: 2,
          rx: 5,
          ry: 5,
          fill: "#666",
        },
        label: {
          text: "Valve",
          textAnchor: "middle",
          textVerticalAnchor: "top",
          x: "calc(0.5*w)",
          y: "calc(h+10)",
          fontSize: 14,
          fontFamily: "sans-serif",
          fill: TEXT_COLOR,
        },
      },
      ports: {
        groups: {
          pipes: {
            position: {
              name: "absolute",
              args: {
                x: "calc(w / 2)",
                y: "calc(h / 2)",
              },
            },
            markup: util.svg`
                          <rect @selector="pipeBody" />
                          <rect @selector="pipeEnd" />
                      `,
            size: { width: 50, height: 30 },
            attrs: {
              portRoot: {
                magnetSelector: "pipeEnd",
              },
              pipeBody: {
                width: "calc(w)",
                height: "calc(h)",
                y: "calc(h / -2)",
                fill: {
                  type: "linearGradient",
                  stops: [
                    { offset: "0%", color: "gray" },
                    { offset: "30%", color: "white" },
                    { offset: "70%", color: "white" },
                    { offset: "100%", color: "gray" },
                  ],
                  attrs: {
                    x1: "0%",
                    y1: "0%",
                    x2: "0%",
                    y2: "100%",
                  },
                },
              },
              pipeEnd: {
                width: 10,
                height: "calc(h+6)",
                y: "calc(h / -2 - 3)",
                stroke: "gray",
                strokeWidth: 3,
                fill: "white",
              },
            },
          },
        },
        items: [
          {
            id: "left",
            group: "pipes",
            z: 0,
            attrs: {
              pipeBody: {
                x: "calc(-1 * w)",
              },
              pipeEnd: {
                x: "calc(-1 * w)",
              },
            },
          },
          {
            id: "right",
            group: "pipes",
            z: 0,
            attrs: {
              pipeEnd: {
                x: "calc(w - 10)",
              },
            },
          },
        ],
      },
    };
  }

  preinitialize() {
    this.markup = util.svg/* xml */ `
          <rect @selector="stem" />
          <path @selector="control" />
          <ellipse @selector="body" />
          <rect @selector="coverFrame" />
          <path @selector="liquid" />
          <rect @selector="cover" />
          <text @selector="label" />
      `;
  }
}

const ControlValveView = dia.ElementView.extend({
  presentationAttributes: dia.ElementView.addPresentationAttributes({
    open: [OPEN_FLAG],
    isSelected: [SELECTED_FLAG],
  }),

  initFlag: [dia.ElementView.Flags.RENDER, OPEN_FLAG, SELECTED_FLAG],

  framePadding: 6,

  liquidAnimation: null,

  confirmUpdate(...args) {
    let flags = dia.ElementView.prototype.confirmUpdate.call(this, ...args);
    this.animateLiquid();
    if (this.hasFlag(flags, OPEN_FLAG)) {
      this.updateCover();
      flags = this.removeFlag(flags, OPEN_FLAG);
    }
    if (this.hasFlag(flags, SELECTED_FLAG)) {
      // YENİ
      this.updateSelectionState();
      flags = this.removeFlag(flags, SELECTED_FLAG);
    }
    return flags;
  },

  // ControlValveView sinfi içərisində
  updateSelectionState() {
    const { model } = this;
    const isSelected = model.get("isSelected");

    // Rəng və qalınlıq dəyərlərini təyin edirik
    const selectColor = isSelected ? SELECT_COLOR : "gray";
    const strokeWidth = isSelected ? 3 : 2;
    const bodyStrokeWidth = isSelected ? 4 : 2;

    // 1. Body (Əsas dairə)
    const [bodyEl] = this.findBySelector("body");
    if (bodyEl) {
      bodyEl.setAttribute("stroke", selectColor);
      bodyEl.setAttribute("stroke-width", bodyStrokeWidth);
    }

    // 2. CoverFrame (Şəkilinizdəki sarı çərçivəyə uyğun gəlir)
    const [coverFrameEl] = this.findBySelector("coverFrame");
    if (coverFrameEl) {
      coverFrameEl.setAttribute("stroke", selectColor);
      coverFrameEl.setAttribute("stroke-width", strokeWidth);
    }

    // 3. Cover - AĞ KVADRAT (Seçiləndə mavi deyil, ağ qalır, lakin çərçivəsi dəyişir)
    const [coverEl] = this.findBySelector("cover");
    if (coverEl) {
      coverEl.setAttribute("stroke", isSelected ? SELECT_COLOR : "#333");
      coverEl.setAttribute("stroke-width", 0); // Koddakı cari dəyər 0-dır, dəyişmirik
      coverEl.setAttribute("fill", "#fff");
    }

    // 4. Control (Yuxarı qübbə)
    const [controlEl] = this.findBySelector("control");
    if (controlEl) {
      controlEl.setAttribute("stroke", isSelected ? SELECT_COLOR : "#333");
      controlEl.setAttribute("stroke-width", strokeWidth);
      controlEl.setAttribute("fill", isSelected ? SELECT_COLOR : "#666");
    }

    // 5. Stem (Gövdə çubuğu)
    const [stemEl] = this.findBySelector("stem");
    if (stemEl) {
      stemEl.setAttribute("stroke", isSelected ? SELECT_COLOR : "#333");
      stemEl.setAttribute("stroke-width", strokeWidth);
      // Şəkilinizdə mavi qübbəni və sarı çərçivəni göstərmisiniz.
      // Qübbə (Control) mavi rənglənibsə, gövdəni də eyni rəng etmək məntiqlidir.
      // Lakin əvvəlki JointJS kodunuzda bu hissə rənglənməyib. Cari koddakı kimi saxlayıram.
      // Düzəliş: Mən sizin JointJS kodunuzdakı 'stem' və 'control' üçün SELECT_COLOR istifadəsini tətbiq etdim.
      stemEl.setAttribute("fill", isSelected ? SELECT_COLOR : "#555");
    }

    // 6. Liquid (Maye axını)
    const [liquidEl] = this.findBySelector("liquid");
    if (liquidEl) {
      liquidEl.setAttribute("stroke", isSelected ? SELECT_COLOR : LIQUID_COLOR);
    }

    // *** Sizin xüsusi tələbinizə uyğun əlavələr (Şəkildəki sarı hissələr) ***

    // 7. Sol Boru Gövdəsi (Body - daxili hissə)
    const [leftPipeBodyEl] = this.findBySelector('[port="left"] .pipeBody');
    if (leftPipeBodyEl) {
      // Şəkilinizdəki boru gövdəsi sarı, lakin JointJS kodu onu daxili gradientlə ağ edir.
      // Seçiləndə borunun rəngini SELECT_COLOR (mavi) edirik.
      if (isSelected) {
        // Borunun orta hissəsini SELECT_COLOR (mavi) ilə doldururuq.
        leftPipeBodyEl.setAttribute("fill", SELECT_COLOR);
      } else {
        // Seçim ləğv olunanda gradient doldurucunu qaytarırıq (JointJS defoltuna uyğun).
        // Qeyd: JointJS-də bu atribut silindikdə defolt gradient tətbiq olunur.
        leftPipeBodyEl.removeAttribute("fill");
      }
      // Kontur xətti
      leftPipeBodyEl.setAttribute("stroke", selectColor);
      leftPipeBodyEl.setAttribute("stroke-width", strokeWidth);
    }

    // 8. Sağ Boru Gövdəsi (Body - daxili hissə)
    const [rightPipeBodyEl] = this.findBySelector('[port="right"] .pipeBody');
    if (rightPipeBodyEl) {
      if (isSelected) {
        rightPipeBodyEl.setAttribute("fill", SELECT_COLOR);
      } else {
        rightPipeBodyEl.removeAttribute("fill");
      }
      rightPipeBodyEl.setAttribute("stroke", selectColor);
      rightPipeBodyEl.setAttribute("stroke-width", strokeWidth);
    }

    // 9. Sol Boru Ucu (PipeEnd - qalın xarici hissə)
    const [leftPipeEndEl] = this.findBySelector('[port="left"] .pipeEnd');
    if (leftPipeEndEl) {
      // Boru ucu çərçivəsi
      leftPipeEndEl.setAttribute("stroke", selectColor);
      leftPipeEndEl.setAttribute("stroke-width", strokeWidth);
      // Boru ucu doldurucusu (JointJS kodunda 'white' idi, sarı hissəyə uyğun olaraq mavi edirik)
      leftPipeEndEl.setAttribute("fill", isSelected ? SELECT_COLOR : "white");
    }

    // 10. Sağ Boru Ucu (PipeEnd - qalın xarici hissə)
    const [rightPipeEndEl] = this.findBySelector('[port="right"] .pipeEnd');
    if (rightPipeEndEl) {
      // Boru ucu çərçivəsi
      rightPipeEndEl.setAttribute("stroke", selectColor);
      rightPipeEndEl.setAttribute("stroke-width", strokeWidth);
      // Boru ucu doldurucusu (JointJS kodunda 'white' idi, sarı hissəyə uyğun olaraq mavi edirik)
      rightPipeEndEl.setAttribute("fill", isSelected ? SELECT_COLOR : "white");
    }
  },
  updateCover() {
    const { model } = this;
    const opening = Math.max(0, Math.min(1, model.get("open") || 0));
    const [coverEl] = this.findBySelector("cover");
    const [coverFrameEl] = this.findBySelector("coverFrame");
    const frameWidth =
      Number(coverFrameEl.getAttribute("width")) - this.framePadding;
    const width = Math.round(frameWidth * (1 - opening));
    coverEl.animate(
      {
        width: [`${width}px`],
      },
      {
        fill: "forwards",
        duration: 200,
      }
    );
  },

  animateLiquid() {
    if (this.liquidAnimation) return;
    const [liquidEl] = this.findBySelector("liquid");
    this.liquidAnimation = liquidEl.animate(
      {
        strokeDashoffset: [0, 24],
      },
      {
        fill: "forwards",
        iterations: Infinity,
        duration: 3000,
      }
    );
  },
});

class HandValve extends dia.Element {
  defaults() {
    return {
      ...super.defaults,
      type: "HandValve",
      size: {
        width: 50,
        height: 50,
      },
      open: 1,
      attrs: {
        root: {
          magnetSelector: "body",
        },
        body: {
          rx: "calc(w / 2)",
          ry: "calc(h / 2)",
          cx: "calc(w / 2)",
          cy: "calc(h / 2)",
          stroke: "gray",
          strokeWidth: 2,
          fill: {
            type: "radialGradient",
            stops: [
              { offset: "70%", color: "white" },
              { offset: "100%", color: "gray" },
            ],
          },
        },
        stem: {
          width: 10,
          height: 30,
          x: "calc(w / 2 - 5)",
          y: -30,
          stroke: "#333",
          strokeWidth: 2,
          fill: "#555",
        },
        handwheel: {
          width: 60,
          height: 10,
          x: "calc(w / 2 - 30)",
          y: -30,
          stroke: "#333",
          strokeWidth: 2,
          rx: 5,
          ry: 5,
          fill: "#666",
        },
        label: {
          text: "Valve",
          textAnchor: "middle",
          textVerticalAnchor: "top",
          x: "calc(0.5*w)",
          y: "calc(h+10)",
          fontSize: "14",
          fontFamily: "sans-serif",
          fill: TEXT_COLOR,
        },
      },
      ports: {
        groups: {
          pipes: {
            position: {
              name: "absolute",
              args: {
                x: "calc(w / 2)",
                y: "calc(h / 2)",
              },
            },
            markup: util.svg`
                          <rect @selector="pipeBody" />
                          <rect @selector="pipeEnd" />
                      `,
            size: { width: 50, height: 30 },
            attrs: {
              portRoot: {
                magnetSelector: "pipeEnd",
              },
              pipeBody: {
                width: "calc(w)",
                height: "calc(h)",
                y: "calc(h / -2)",
                fill: {
                  type: "linearGradient",
                  stops: [
                    { offset: "0%", color: "gray" },
                    { offset: "30%", color: "white" },
                    { offset: "70%", color: "white" },
                    { offset: "100%", color: "gray" },
                  ],
                  attrs: {
                    x1: "0%",
                    y1: "0%",
                    x2: "0%",
                    y2: "100%",
                  },
                },
              },
              pipeEnd: {
                width: 10,
                height: "calc(h+6)",
                y: "calc(h / -2 - 3)",
                stroke: "gray",
                strokeWidth: 3,
                fill: "white",
              },
            },
          },
        },
        items: [
          {
            id: "left",
            group: "pipes",
            z: 0,
            attrs: {
              pipeBody: {
                x: "calc(-1 * w)",
              },
              pipeEnd: {
                x: "calc(-1 * w)",
              },
            },
          },
          {
            id: "right",
            group: "pipes",
            z: 0,
            attrs: {
              pipeEnd: {
                x: "calc(w - 10)",
              },
            },
          },
        ],
      },
    };
  }

  preinitialize() {
    this.markup = util.svg/* xml */ `
          <rect @selector="stem" />
          <rect @selector="handwheel" />
          <ellipse @selector="body" />
          <text @selector="label" />
      `;
  }

  get open() {
    return this.get("open") || 1;
  }

  set open(value) {
    this.set("open", value);
  }

  close() {
    this.open = 0;
  }

  openValve() {
    this.open = 1;
  }

  toggle() {
    this.open = this.open === 1 ? 0 : 1;
  }
}

const HandValveView = dia.ElementView.extend({
  presentationAttributes: dia.ElementView.addPresentationAttributes({
    open: [OPEN_FLAG],
  }),

  initFlag: [dia.ElementView.Flags.RENDER, OPEN_FLAG],

  confirmUpdate(...args) {
    let flags = dia.ElementView.prototype.confirmUpdate.call(this, ...args);
    if (this.hasFlag(flags, OPEN_FLAG)) {
      this.updateValveState();
      flags = this.removeFlag(flags, OPEN_FLAG);
    }
    return flags;
  },

  updateValveState() {
    const { model } = this;
    const isOpen = model.get("open") === 1;

    const [handwheelEl] = this.findBySelector("handwheel");
    if (handwheelEl) {
      handwheelEl.style.fill = isOpen ? "#666" : "#999";
    }

    const [stemEl] = this.findBySelector("stem");
    if (stemEl) {
      stemEl.style.fill = isOpen ? "#555" : "#888";
    }
  },
});

class LiquidTank extends dia.Element {
  defaults() {
    return {
      ...super.defaults,
      type: "LiquidTank",
      size: {
        width: 160,
        height: 300,
      },
      attrs: {
        root: {
          magnetSelector: "body",
        },
        legs: {
          fill: "none",
          stroke: "#350100",
          strokeWidth: 8,
          strokeLinecap: "round",
          d: "M 20 calc(h) l -5 10 M calc(w - 20) calc(h) l 5 10",
        },
        body: {
          stroke: "gray",
          strokeWidth: 4,
          x: 0,
          y: 0,
          width: "calc(w)",
          height: "calc(h)",
          rx: 120,
          ry: 10,
          fill: {
            type: "linearGradient",
            stops: [
              { offset: "0%", color: "gray" },
              { offset: "30%", color: "white" },
              { offset: "70%", color: "white" },
              { offset: "100%", color: "gray" },
            ],
          },
        },
        top: {
          x: 0,
          y: 20,
          width: "calc(w)",
          height: 20,
          fill: "none",
          stroke: "gray",
          strokeWidth: 2,
        },
        label: {
          text: "Tank 1",
          textAnchor: "middle",
          textVerticalAnchor: "top",
          x: "calc(w / 2)",
          y: "calc(h + 10)",
          fontSize: 14,
          fontFamily: "sans-serif",
          fill: TEXT_COLOR,
        },
      },
    };
  }

  preinitialize() {
    this.markup = util.svg/* xml */ `
            <path @selector="legs"/>
            <rect @selector="body"/>
            <rect @selector="top"/>
            <text @selector="label" />
        `;
  }

  get level() {
    return this.get("level") || 0;
  }

  set level(level) {
    const newLevel = Math.max(0, Math.min(100, level));
    this.set("level", newLevel);
  }
}

const LEVEL_FLAG = "LEVEL";

const PanelView = dia.ElementView.extend({
  presentationAttributes: dia.ElementView.addPresentationAttributes({
    level: [LEVEL_FLAG],
    color: [LEVEL_FLAG],
  }),

  initFlag: [dia.ElementView.Flags.RENDER, LEVEL_FLAG],

  confirmUpdate(...args) {
    let flags = dia.ElementView.prototype.confirmUpdate.call(this, ...args);
    if (this.hasFlag(flags, LEVEL_FLAG)) {
      this.updateLevel();
      flags = this.removeFlag(flags, LEVEL_FLAG);
    }
    return flags;
  },

  updateLevel() {
    const { model } = this;
    const level = Math.max(0, Math.min(100, model.get("level") || 0));
    const color = model.get("color") || "red";
    const [liquidEl] = this.findBySelector("liquid");
    const [windowEl] = this.findBySelector("frame");

    if (liquidEl && windowEl) {
      const windowHeight = Number(windowEl.getAttribute("height"));
      const height = Math.round((windowHeight * level) / 100);

      liquidEl.animate(
        {
          height: [`${height}px`],
          fill: [color],
        },
        {
          fill: "forwards",
          duration: 1000,
        }
      );
    }
  },
});

class ConicTank extends dia.Element {
  defaults() {
    return {
      ...super.defaults,
      type: "ConicTank",
      size: {
        width: 160,
        height: 100,
      },
      attrs: {
        root: {
          magnetSelector: "body",
        },
        body: {
          stroke: "gray",
          strokeWidth: 4,
          x: 0,
          y: 0,
          width: "calc(w)",
          height: "calc(h)",
          rx: 120,
          ry: 10,
          fill: {
            type: "linearGradient",
            stops: [
              { offset: "0%", color: "gray" },
              { offset: "30%", color: "white" },
              { offset: "70%", color: "white" },
              { offset: "100%", color: "gray" },
            ],
          },
        },
        top: {
          x: 0,
          y: 20,
          width: "calc(w)",
          height: 20,
          fill: "none",
          stroke: "gray",
          strokeWidth: 2,
        },
        bottom: {
          d: "M 0 0 L calc(w) 0 L calc(w / 2 + 10) 70 h -20 Z",
          transform: "translate(0, calc(h - 10))",
          stroke: "gray",
          strokeLinejoin: "round",
          strokeWidth: 2,
          fill: {
            type: "linearGradient",
            stops: [
              { offset: "10%", color: "#aaa" },
              { offset: "30%", color: "#fff" },
              { offset: "90%", color: "#aaa" },
            ],
            attrs: {
              gradientTransform: "rotate(-10)",
            },
          },
        },
        label: {
          text: "Tank 2",
          textAnchor: "middle",
          textVerticalAnchor: "bottom",
          x: "calc(w / 2)",
          y: -10,
          fontSize: 14,
          fontFamily: "sans-serif",
          fill: TEXT_COLOR,
        },
      },
    };
  }

  preinitialize() {
    this.markup = util.svg/* xml */ `
          <path @selector="bottom"/>
          <rect @selector="body"/>
          <rect @selector="top"/>
          <text @selector="label" />
      `;
  }
}

class Panel extends dia.Element {
  defaults() {
    return {
      ...super.defaults,
      type: "Panel",
      size: {
        width: 100,
        height: 230,
      },
      level: 0,
      attrs: {
        root: {
          magnetSelector: "panelBody",
        },
        panelBody: {
          x: 0,
          y: 0,
          width: "calc(w)",
          height: "calc(h)",
          rx: 1,
          ry: 1,
          fill: "lightgray",
          stroke: "gray",
          strokeWidth: 1,
        },
        panelWindow: {
          transform: "translate(10, 10) rotate(180) translate(-40,-205)",
        },
        panelTicks: {
          transform: "translate(55, 15)",
          d: `M 0 0 h 8 M 0 ${step} h 8 M 0 ${step * 2} h 8 M 0 ${
            step * 3
          } h 8 M 0 ${step * 4} h 8 M 0 ${step * 5} h 8 M 0 ${
            step * 6
          } h 8 M 0 ${step * 7} h 8 M 0 ${step * 8} h 8 M 0 ${
            step * 9
          } h 8 M 0 ${step * 10} h 8`,
          fill: "none",
          stroke: "black",
          strokeWidth: 2,
          strokeLinecap: "round",
        },
        panelValues: {
          text: "100\n90\n80\n70\n60\n50\n40\n30\n20\n10\n0",
          textAnchor: "middle",
          textVerticalAnchor: "top",
          x: 80,
          y: 10,
          lineHeight: step,
          fontSize: 14,
          fontFamily: "sans-serif",
        },
        frame: {
          width: 40,
          height: 200,
          rx: 1,
          ry: 1,
          fill: "none",
          stroke: "black",
          strokeWidth: 3,
        },
        liquid: {
          x: 0,
          y: 0,
          width: 40,
          height: 0,
          stroke: "black",
          strokeWidth: 2,
          strokeOpacity: 0.2,
          fill: MIN_LIQUID_COLOR,
        },
        glass: {
          x: 0,
          y: 0,
          width: 40,
          height: 200,
          fill: "blue",
          stroke: "none",
          fillOpacity: 0.1,
        },
        label: {
          text: "Tank 1",
          textAnchor: "middle",
          textVerticalAnchor: "top",
          x: "calc(w / 2)",
          y: "calc(h + 10)",
          fontSize: 20,
          fontFamily: "sans-serif",
          fill: TEXT_COLOR,
        },
      },
    };
  }

  preinitialize() {
    this.markup = util.svg/* xml */ `
            <rect @selector="panelBody"/>
            <path @selector="panelTicks"/>
            <text @selector="panelValues" />
            <g @selector="panelWindow">
                <rect @selector="glass"/>
                <rect @selector="liquid"/>
                <rect @selector="frame"/>
            </g>
      `;
  }
}

class Pipe extends dia.Link {
  defaults() {
    return {
      ...super.defaults,
      type: "Pipe",
      z: -1,
      router: { name: "rightAngle" },
      flow: 1,
      attrs: {
        liquid: {
          connection: true,
          stroke: LIQUID_COLOR,
          strokeWidth: 10,
          strokeLinejoin: "round",
          strokeLinecap: "square",
          strokeDasharray: "10,20",
        },
        line: {
          connection: true,
          stroke: "#eee",
          strokeWidth: 10,
          strokeLinejoin: "round",
          strokeLinecap: "round",
        },
        outline: {
          connection: true,
          stroke: "#444",
          strokeWidth: 16,
          strokeLinejoin: "round",
          strokeLinecap: "round",
        },
      },
    };
  }

  preinitialize() {
    this.markup = util.svg/* xml */ `
            <path @selector="outline" fill="none"/>
            <path @selector="line" fill="none"/>
            <path @selector="liquid" fill="none"/>
        `;
  }
}

const PipeView = dia.LinkView.extend({
  presentationAttributes: dia.LinkView.addPresentationAttributes({
    flow: [FLOW_FLAG],
  }),

  initFlag: [...dia.LinkView.prototype.initFlag, FLOW_FLAG],

  flowAnimation: null,

  confirmUpdate(...args) {
    let flags = dia.LinkView.prototype.confirmUpdate.call(this, ...args);
    if (this.hasFlag(flags, FLOW_FLAG)) {
      this.updateFlow();
      flags = this.removeFlag(flags, FLOW_FLAG);
    }
    return flags;
  },

  getFlowAnimation() {
    let { flowAnimation } = this;
    if (flowAnimation) return flowAnimation;
    const [liquidEl] = this.findBySelector("liquid");
    const keyframes = { strokeDashoffset: [90, 0] };
    flowAnimation = liquidEl.animate(keyframes, {
      fill: "forwards",
      duration: 1000,
      iterations: Infinity,
    });
    this.flowAnimation = flowAnimation;
    return flowAnimation;
  },

  updateFlow() {
    const { model } = this;
    const flowRate = model.get("flow") || 0;
    const animation = this.getFlowAnimation();

    if (flowRate === 0) {
      animation.pause();
      const [liquidEl] = this.findBySelector("liquid");
      liquidEl.style.stroke = "#ccc";
    } else {
      animation.playbackRate = flowRate;
      animation.play();
      const [liquidEl] = this.findBySelector("liquid");
      liquidEl.style.stroke = LIQUID_COLOR;
    }
  },
});

class Zone extends joint.dia.Element {
  defaults() {
    return {
      ...super.defaults,
      type: "Zone",
      size: {
        width: 120,
        height: 40,
      },
      attrs: {
        body: {
          fill: "#ffffff",
          stroke: "#cad8e3",
          strokeWidth: 1,
          d: "M 0 calc(0.5*h) calc(0.5*h) 0 H calc(w) V calc(h) H calc(0.5*h) Z",
        },
        label: {
          fontSize: 14,
          fontFamily: "sans-serif",
          fontWeight: "bold",
          fill: LIQUID_COLOR,
          textVerticalAnchor: "middle",
          textAnchor: "middle",
          x: "calc(w / 2 + 10)",
          y: "calc(h / 2)",
        },
      },
    };
  }

  preinitialize() {
    this.markup = util.svg/* xml */ `
            <path @selector="body"/>
            <text @selector="label"/>
        `;
  }
}

class Join extends dia.Element {
  defaults() {
    return {
      ...super.defaults,
      type: "Join",
      size: {
        width: 30,
        height: 30,
      },
      attrs: {
        body: {
          fill: "#eee",
          stroke: "#666",
          strokeWidth: 2,
          d: "M 10 0 H calc(w - 10) l 10 10 V calc(h - 10) l -10 10 H 10 l -10 -10 V 10 Z",
        },
      },
    };
  }

  preinitialize() {
    this.markup = util.svg/* xml */ `
            <path @selector="body"/>
        `;
  }
}

const namespace = {
  ...shapes,
  Zone,
  Pipe,
  PipeView,
  LiquidTank,
  ConicTank,
  Panel,
  PanelView,
  Pump,
  PumpView,
  ControlValve,
  ControlValveView,
  HandValve,
  HandValveView,
  Join,
};

const graph = new dia.Graph(
  {},
  {
    cellNamespace: namespace,
  }
);

const paper = new dia.Paper({
  model: graph,
  width: "100%",
  height: "100%",
  async: true,
  frozen: true,
  sorting: dia.Paper.sorting.APPROX,
  background: { color: "#434141ff" },
  interactive: {
    linkMove: false,
    stopDelegation: false,
  },
  cellViewNamespace: namespace,
  defaultAnchor: {
    name: "perpendicular",
  },
});

paperContainerEl.appendChild(paper.el);

// Tanks

const tank1 = new LiquidTank({
  position: { x: 50, y: 250 },
});
const panel1 = new Panel({
  position: { x: 70, y: 300 },
});

// When the tank level changes, update the panel level and color.
panel1.listenTo(tank1, "change:level", (_, level) => {
  const color =
    level > 80
      ? MAX_LIQUID_COLOR
      : level < 20
      ? MIN_LIQUID_COLOR
      : LIQUID_COLOR;
  panel1.set({ level, color });
});

tank1.addTo(graph);
panel1.addTo(graph);
tank1.embed(panel1);

// Tank 2 - A layout-una uyğun olaraq sağ yuxarıda

const tank2 = new ConicTank({
  position: { x: 1350, y: 100 },
});

tank2.addTo(graph);

// Pumps - Mərkəzdə

const pump1 = new Pump({
  position: { x: 690, y: 250 },
  attrs: {
    label: {
      text: "Pump 1",
    },
  },
});

pump1.addTo(graph);
pump1.power = 1;

const pump2 = new Pump({
  position: { x: 690, y: 450 },
  attrs: {
    label: {
      text: "Pump 2",
    },
  },
});

pump2.addTo(graph);
pump2.power = 0;

// CTRL Valves - Tank 1-dən sonra

const controlValve1 = new ControlValve({
  position: { x: 420, y: 295 },
  open: 0.75,
  attrs: {
    label: {
      text: "CTRL Valve 1",
    },
  },
});

controlValve1.addTo(graph);

const controlValve3 = new ControlValve({
  position: { x: 420, y: 495 },
  open: 0.5,
  attrs: {
    label: {
      text: "CTRL Valve 3",
    },
  },
});

controlValve3.addTo(graph);

// Zones

const zone1 = new Zone({
  position: { x: 50, y: 600 },
  attrs: {
    label: {
      text: "Zone 1",
    },
  },
});

const zone2 = new Zone({
  position: { x: 1470, y: 600 },
  attrs: {
    label: {
      text: "Zone 2",
    },
  },
});

graph.addCells([zone1, zone2]);

// Hand Valves

const controlValve5 = new ControlValve({
  position: { x: 1400, y: 350 },
  open: 1,
  angle: 270,
  attrs: {
    label: {
      text: "CTRL Valve 5",
    },
  },
});

controlValve5.addTo(graph);

const controlValve2 = new ControlValve({
  position: { x: 980, y: 245 },
  open: 1,
  attrs: {
    label: {
      text: "CTRL Valve 2",
    },
  },
});

controlValve2.addTo(graph);

const controlValve4 = new ControlValve({
  position: { x: 980, y: 445 },
  open: 0,
  attrs: {
    label: {
      text: "CTRL Valve 4",
    },
  },
});

controlValve4.addTo(graph);

// Joins

const join1 = new Join({
  position: { x: 1202, y: 460 },
});

join1.addTo(graph);

const join2 = new Join({
  position: { x: 1340, y: 605 },
});

join2.addTo(graph);

// Pipes

const tank1Pipe1 = new Pipe({
  source: {
    id: tank1.id,
    anchor: { name: "right", args: { dy: -25 } },
    connectionPoint: { name: "anchor" },
  },
  target: {
    id: controlValve1.id,
    port: "left",
    anchor: { name: "left" },
  },
});

tank1Pipe1.addTo(graph);

const tank1Pipe2 = new Pipe({
  source: {
    id: tank1.id,
    anchor: { name: "bottomRight", args: { dy: -40 } },
    connectionPoint: { name: "anchor" },
  },
  target: {
    id: controlValve3.id,
    port: "left",
    anchor: { name: "left" },
    connectionPoint: { name: "anchor" },
  },
});

tank1Pipe2.addTo(graph);

const tank2Pipe1 = new Pipe({
  source: {
    id: tank2.id,
    selector: "bottom",
    anchor: { name: "bottom" },
    connectionPoint: { name: "anchor" },
  },
  target: {
    id: controlValve5.id,
    port: "right",
    anchor: { name: "right", args: { rotate: true } },
    connectionPoint: { name: "anchor" },
  },
});

tank2Pipe1.addTo(graph);

const ctrlValve1Pipe1 = new Pipe({
  source: { id: controlValve1.id, port: "right", anchor: { name: "right" } },
  target: { id: pump1.id, port: "left", anchor: { name: "left" } },
});

ctrlValve1Pipe1.addTo(graph);

const valve2Pipe1 = new Pipe({
  source: {
    id: controlValve2.id,
    port: "right",
    anchor: { name: "right", args: { rotate: true } },
    connectionPoint: { name: "anchor" },
  },
  target: {
    id: join1.id,
    anchor: { name: "top" },
    connectionPoint: { name: "anchor" },
  },
});

valve2Pipe1.addTo(graph);

const valve1Pipe1 = new Pipe({
  source: {
    id: controlValve5.id,
    port: "left",
    anchor: { name: "left", args: { rotate: true } },
    connectionPoint: { name: "anchor" },
  },
  target: {
    id: join2.id,
    anchor: { name: "top" },
    connectionPoint: { name: "anchor" },
  },
});

valve1Pipe1.addTo(graph);

const pump1Pipe1 = new Pipe({
  source: {
    id: pump1.id,
    port: "right",
    anchor: { name: "right", args: { rotate: true } },
    connectionPoint: { name: "anchor" },
  },
  target: {
    id: controlValve2.id,
    port: "left",
    anchor: { name: "left", args: { rotate: true } },
    connectionPoint: { name: "anchor" },
  },
});

pump1Pipe1.addTo(graph);

const valve3Pipe1 = new Pipe({
  source: {
    id: controlValve4.id,
    port: "right",
    anchor: { name: "right", args: { rotate: true } },
    connectionPoint: { name: "anchor" },
  },
  target: {
    id: join1.id,
    anchor: { name: "left" },
    connectionPoint: { name: "anchor" },
  },
});

valve3Pipe1.addTo(graph);

const pump2Pipe1 = new Pipe({
  source: {
    id: pump2.id,
    port: "right",
    anchor: { name: "right", args: { rotate: true } },
    connectionPoint: { name: "anchor" },
  },
  target: {
    id: controlValve4.id,
    port: "left",
    anchor: { name: "left", args: { rotate: true } },
    connectionPoint: { name: "anchor" },
  },
});

pump2Pipe1.addTo(graph);

const ctrlValve2Pipe1 = new Pipe({
  source: { id: controlValve3.id, port: "right", anchor: { name: "right" } },
  target: {
    id: pump2.id,
    port: "left",
    anchor: { name: "left", args: { rotate: true } },
    connectionPoint: { name: "anchor" },
  },
});

ctrlValve2Pipe1.addTo(graph);

const zone1Pipe1 = new Pipe({
  source: {
    id: zone1.id,
    port: "left",
    anchor: { name: "left", args: { rotate: true, dx: 10 } },
    connectionPoint: { name: "anchor" },
  },
  target: {
    id: tank1.id,
    anchor: { name: "bottomLeft", args: { dy: -30 } },
    connectionPoint: { name: "anchor" },
  },
});

zone1Pipe1.addTo(graph);

const join1Pipe1 = new Pipe({
  source: {
    id: join1.id,
    anchor: { name: "bottom" },
    connectionPoint: { name: "anchor" },
  },
  target: {
    id: join2.id,
    anchor: { name: "left" },
    connectionPoint: { name: "anchor" },
  },
});

join1Pipe1.addTo(graph);

const join2Pipe1 = new Pipe({
  source: {
    id: join2.id,
    anchor: { name: "right" },
    connectionPoint: { name: "anchor" },
  },
  target: {
    id: zone2.id,
    anchor: { name: "left", args: { dx: 10 } },
    connectionPoint: { name: "anchor" },
  },
});

join2Pipe1.addTo(graph);

// Charts

const maxPoints = 10;
const tankChart = new shapes.chart.Plot({
  position: { x: 50, y: 40 },
  size: { width: 300, height: 150 },
  series: [
    {
      name: "level",
      interpolate: "linear",
      showLegend: false,
      fillPadding: { top: 10 },
      data: Array.from({ length: maxPoints }).map((_, i) => ({
        x: i,
        y: START_LIQUID,
      })),
    },
  ],
  axis: {
    "y-axis": {
      min: 0,
      max: 100,
      ticks: 10,
    },
    "x-axis": {
      tickFormat: function (t) {
        const d = new Date(t * 1000);
        return (
          d.getMinutes().toString().padStart(2, "0") +
          ":" +
          d.getSeconds().toString().padStart(2, "0")
        );
      },
    },
  },
  padding: 0,
  markings: [
    {
      name: "max",
      start: { y: 80 },
    },
    {
      name: "min",
      end: { y: 20 },
    },
  ],
  attrs: {
    ".": {
      "font-family": "sans-serif",
    },
    ".level path": {
      stroke: "#0075f2",
      "stroke-width": 1,
      "stroke-opacity": "0.8",
      fill: "#0075f2",
      "fill-opacity": "0.3",
    },
    ".marking.max rect": {
      fill: MAX_LIQUID_COLOR,
      height: 3,
    },
    ".marking.min rect": {
      fill: MIN_LIQUID_COLOR,
      height: 3,
    },
    ".point circle": {
      fill: "#0075f2",
      stroke: "none",
      opacity: 1,
    },
    ".y-axis > path, .x-axis > path": {
      stroke: "#131e29",
      "stroke-width": 2,
    },
    ".background rect": {
      fill: "#999",
      "fill-opacity": "0.1",
    },
  },
});

tankChart.addTo(graph);

const tankChartLink = new shapes.standard.Link({
  source: { id: tankChart.id },
  target: { id: tank1.id },
  attrs: {
    line: {
      strokeDasharray: "5 5",
      targetMarker: null,
      stroke: "#aaa",
    },
  },
});

tankChartLink.addTo(graph);

const gauge1 = new shapes.chart.Knob({
  position: { x: 450, y: 100 },
  size: { width: 120, height: 120 },
  min: 0,
  max: 10,
  step: 0.1,
  value: 1,
  fill: PRESSURE_COLOR,
  attrs: {
    root: {
      "font-family": "sans-serif",
    },
  },
  serieDefaults: {
    startAngle: 90,
    label: "Ⓟ bar",
  },
  sliceDefaults: {
    legendLabel: "{value:.1f}",
    onClickEffect: { type: "none" },
  },
});
gauge1.addTo(graph);

const gauge1Link = new shapes.standard.Link({
  source: { id: gauge1.id, anchor: { name: "bottom" } },
  target: { id: ctrlValve1Pipe1.id },
  z: -1,
  attrs: {
    line: {
      strokeDasharray: "5 5",
      targetMarker: {
        type: "circle",
        r: 12,
        fill: "#eee",
        stroke: "#666",
        "stroke-width": 2,
      },
      stroke: "#aaa",
    },
  },
});

gauge1Link.addTo(graph);

const gauge2 = gauge1.clone();
const gauge2Link = gauge1Link.clone();

gauge2.position(600, 580);

gauge2Link.source({ id: gauge2.id, anchor: { name: "bottom" } });
gauge2Link.target({ id: ctrlValve2Pipe1.id });

gauge2.addTo(graph);
gauge2Link.addTo(graph);

// Controls
// A custom highlighters using the foreignObject element to embed HTML form controls
// The styling is done in CSS

const PumpControl = dia.HighlighterView.extend({
  UPDATE_ATTRIBUTES: ["power"],
  tagName: "g",
  children: util.svg/* xml */ `
        <foreignObject width="20" height="20">
            <div class="jj-checkbox" xmlns="http://www.w3.org/1999/xhtml">
                <input @selector="input" class="jj-checkbox-input" type="checkbox" style="width: 14px; height: 14px; box-sizing: border-box; margin: 2px;"/>
            </div>
        </foreignObject>
    `,
  events: {
    "change input": "onChange",
  },
  attributes: {
    transform: "translate(5, 5)",
  },
  highlight: function (cellView) {
    this.renderChildren();
    this.childNodes.input.checked = Boolean(cellView.model.power);
  },
  onChange: function (evt) {
    this.cellView.model.power = evt.target.checked ? 1 : 0;
  },
});

const ToggleValveControl = dia.HighlighterView.extend({
  UPDATE_ATTRIBUTES: ["open"],
  children: util.svg/* xml */ `
        <foreignObject width="100" height="50">
            <div class="jj-switch" xmlns="http://www.w3.org/1999/xhtml">
                <div @selector="label" class="jj-switch-label" style=""></div>
                <button @selector="buttonOn" class="jj-switch-on">open</button>
                <button @selector="buttonOff" class="jj-switch-off">close</button>
            </div>
        </foreignObject>
    `,
  events: {
    "click button": "onButtonClick",
  },
  highlight: function (cellView) {
    this.renderChildren();
    const { model } = cellView;
    const { el, childNodes } = this;
    const size = model.size();
    const isOpen = model.get("open") === 1;
    el.setAttribute(
      "transform",
      `translate(${size.width / 2 - 50}, ${size.height + 10})`
    );
    childNodes.buttonOn.disabled = isOpen;
    childNodes.buttonOff.disabled = !isOpen;
    childNodes.label.textContent = model.attr("label/text");
  },
  onButtonClick: function (evt) {
    const { model } = this.cellView;
    const target = evt.target;

    if (target.classList.contains("jj-switch-on")) {
      model.open = 1;
    } else if (target.classList.contains("jj-switch-off")) {
      model.open = 0;
    }
  },
});

const SliderValveControl = dia.HighlighterView.extend({
  UPDATE_ATTRIBUTES: ["open"],
  children: util.svg/* xml */ `
        <foreignObject width="100" height="60">
            <div class="jj-slider" xmlns="http://www.w3.org/1999/xhtml">
                <div @selector="label" class="jj-slider-label" style="">Valve 4</div>
                <input @selector="slider" class="jj-slider-input" type="range" min="0" max="100" step="25" style="width:100%;"/>
                <output @selector="value" class="jj-slider-output"></output>
            </div>
        </foreignObject>
    `,
  events: {
    "input input": "onInput",
  },
  highlight: function (cellView) {
    const { name = "" } = this.options;
    const { model } = cellView;
    const size = model.size();
    if (!this.childNodes) {
      this.renderChildren();
      this.childNodes.slider.value = model.get("open") * 100;
    }
    this.el.setAttribute(
      "transform",
      `translate(${size.width / 2 - 50}, ${size.height + 10})`
    );
    this.childNodes.label.textContent = name;
    this.childNodes.value.textContent = this.getSliderTextValue(
      model.get("open")
    );
  },
  getSliderTextValue: function (value = 0) {
    if (value === 0) {
      return "Closed";
    }
    if (value === 1) {
      return "Open";
    }
    return `${value * 100}% open`;
  },
  onInput: function (evt) {
    this.cellView.model.set("open", Number(evt.target.value) / 100);
  },
});

// Create all controls and add them to the graph
addControls(paper);

// Transform the paper so that the content fits the viewport
paper.transformToFitContent({
  useModelGeometry: true,
  padding: { top: 40, bottom: 40, left: 40, right: 40 },
  horizontalAlign: "middle",
  verticalAlign: "middle",
});

// Scale down slightly
paper.scale(0.7);

// Start rendering the content and highlighters
paper.unfreeze();

// Toolbar

const toolbar = new ui.Toolbar({
  tools: [
    {
      type: "label",
      name: "title",
      text: "SCADA: Piping & Instrumentation Diagram",
    },
    {
      type: "separator",
    },
    {
      type: "checkbox",
      name: "controls",
      label: "Controls",
      value: true,
    },
    {
      type: "checkbox",
      name: "instrumentation",
      label: "Instrumentation",
      value: true,
    },
    {
      type: "separator",
    },
    {
      type: "label",
      text: "Color",
    },
    {
      type: "color-picker",
      name: "color",
      value: getComputedStyle(document.documentElement).getPropertyValue(
        "--accent-color"
      ),
    },
  ],
});

toolbarContainerEl.appendChild(toolbar.el);

toolbar.render();
toolbar.on({
  "controls:change": (value) => {
    if (value) {
      addControls(paper);
    } else {
      removeControls(paper);
    }
  },
  "instrumentation:change": (value) => {
    if (value) {
      addCharts(paper);
    } else {
      removeCharts(paper);
    }
  },
  "color:input": (value) => {
    document.documentElement.style.setProperty("--accent-color", value);
  },
});

function addControls(paper) {
  const graph = paper.model;
  graph.getElements().forEach((cell) => {
    switch (cell.get("type")) {
      case "ControlValve":
        SliderValveControl.add(cell.findView(paper), "root", "slider", {
          name: cell.attr("label/text"),
        });
        break;
      case "HandValve":
        ToggleValveControl.add(cell.findView(paper), "root", "button");
        break;
      case "Pump":
        PumpControl.add(cell.findView(paper), "root", "selection");
        break;
    }
  });
}

function removeControls(paper) {
  SliderValveControl.removeAll(paper);
  ToggleValveControl.removeAll(paper);
  PumpControl.removeAll(paper);
}

function addCharts(paper) {
  paper.options.viewport = null;
}

function removeCharts(paper) {
  const chartTypes = ["chart.Knob", "chart.Plot", "standard.Link"];
  paper.options.viewport = (view) => {
    return !chartTypes.includes(view.model.get("type"));
  };
}

// Simulation
// A dummy system for the purpose of this demo

tank1.level = START_LIQUID;

let extraLiquid = 0;

setInterval(function () {
  const tank1Level = tank1.level;
  const liquidIn = Math.random() * 15;

  let newLevel = tank1Level + liquidIn;
  if (newLevel >= 100) {
    extraLiquid += newLevel - 100;
  } else {
    extraLiquid = 0;
  }

  // Tank 1 Instrumentation
  tankChart.addPoint(
    { x: tankChart.lastPoint("level").x + 1, y: tank1Level },
    "level",
    { maxLen: maxPoints }
  );

  // Tank 1 Pipes
  const tank1Pipe1Flow = tank1Level > 70 ? 1 : 0;
  const tank1Pipe2Flow = tank1Level > 0 ? 1 : 0;
  tank1Pipe1.set("flow", tank1Pipe1Flow);
  tank1Pipe2.set("flow", tank1Pipe2Flow);

  // CTRL Valve 1
  const ctrlValve1Open = controlValve1.get("open");
  const ctrlValve1Pipe1Flow = tank1Pipe1Flow * ctrlValve1Open;
  ctrlValve1Pipe1.set("flow", ctrlValve1Pipe1Flow);

  // CTRL Valve 2
  const ctrlValve2Open = controlValve3.get("open");
  const ctrlValve2Pipe1Flow = tank1Pipe2Flow * ctrlValve2Open;
  ctrlValve2Pipe1.set("flow", ctrlValve2Pipe1Flow);

  // Pump 1
  const pump1Power = pump1.power;
  const pump1Pipe1Flow = ctrlValve1Pipe1Flow * (1 + 2 * pump1Power);
  pump1Pipe1.set("flow", pump1Pipe1Flow);

  // Pump 2
  const pump2Power = pump2.power;
  const pump2Pipe1Flow = ctrlValve2Pipe1Flow * (1 + 2 * pump2Power);
  pump2Pipe1.set("flow", pump2Pipe1Flow);

  // Hand Valve 2 - AÇIK/KAPALI durumuna göre akışı kontrol et
  const controlValve2Open = controlValve2.get("open");
  const controlValve2Pipe1Flow = controlValve2Open === 1 ? pump1Pipe1Flow : 0;
  valve2Pipe1.set("flow", controlValve2Pipe1Flow);

  // Hand Valve 3 - AÇIK/KAPALI durumuna göre akışı kontrol et
  const controlValve4Open = controlValve4.get("open");
  const controlValve4Pipe1Flow = controlValve4Open === 1 ? pump2Pipe1Flow : 0;
  valve3Pipe1.set("flow", controlValve4Pipe1Flow);

  // Join 1
  const join1Pipe1Flow = controlValve2Pipe1Flow + controlValve4Pipe1Flow;
  join1Pipe1.set("flow", join1Pipe1Flow);

  // Tank 2
  const tank2Pipe1Flow = 0.5; // constant flow
  tank2Pipe1.set("flow", tank2Pipe1Flow);

  // Hand Valve 1 - AÇIK/KAPALI durumuna göre akışı kontrol et
  const controlValve5Open = controlValve5.get("open");
  const controlValve5Pipe1Flow = controlValve5Open === 1 ? tank2Pipe1Flow : 0;
  valve1Pipe1.set("flow", controlValve5Pipe1Flow);

  // Join 2
  const join2Pipe1Flow = join1Pipe1Flow + controlValve5Pipe1Flow;
  join2Pipe1.set("flow", join2Pipe1Flow);

  // Tank1
  const liquidOut = join2Pipe1Flow * 4;
  tank1.level = tank1Level + liquidIn - liquidOut;

  // Gauge 1
  let pressure1 = ctrlValve1Pipe1Flow * 10;
  if (pressure1 > 0) {
    pressure1 += Math.min(30, extraLiquid * Math.max(1.1 - controlValve2Open));
    if (controlValve2Open === 0) {
      pressure1 += Math.max(0, tank1Level - 70) * 0.3;
    }
  }
  gauge1.transition("value", pressure1 / 10);
  gauge1.transition(
    "fill",
    pressure1 > 30 ? MAX_PRESSURE_COLOR : PRESSURE_COLOR,
    { valueFunction: util.interpolate.hexColor, duration: 1000 }
  );

  // Gauge 2
  let pressure2 = ctrlValve2Pipe1Flow * 10;
  if (pressure2 > 0) {
    pressure2 += Math.min(30, extraLiquid * Math.max(1.1 - controlValve4Open));
    if (controlValve4Open === 0) {
      pressure2 += tank1Level * 0.3;
    }
  }
  gauge2.transition("value", pressure2 / 10);
  gauge2.transition(
    "fill",
    pressure2 > 30 ? MAX_PRESSURE_COLOR : PRESSURE_COLOR,
    { valueFunction: util.interpolate.hexColor, duration: 1000 }
  );
}, 1000);

// Yeni əlavə: sidebar-dan aktiv vananı diagramdakı ControlValve modelinə map edən funksiya
// script.js (Düzəldilmiş versiya)
// Yeni əlavə: sidebar-dan aktiv vananı diagramdakı ControlValve modelinə map edən funksiya

// Yeni əlavə: faiz (%) qəbul edir, uyğun ControlValve modelinin "open" sahəsini yeniləyir (0-1)
// script.js (Bu, yeganə diagram yeniləmə funksiyası olmalıdır
// Bu funksiya əsas index.html səhifəsindən (iframe-in valideynindən) çağırılacaq.
// ... (əvvəlki kod)

// Yeni əlavə: faiz (%) qəbul edir, uyğun ControlValve modelinin "open" sahəsini yeniləyir (0-1)
// Bu funksiya əsas index.html səhifəsindən (iframe-in valideynindən) çağırılacaq.
// New: expose a function that updates a valve's open percentage and supports options
window.setDiagramValveOpen = function (percentage, activeValveName, opts = {}) {
  const allValves = [
    controlValve1,
    controlValve2,
    controlValve3,
    controlValve4,
    controlValve5,
  ];
  let targetValveModel = null;

  // normalize percentage
  const p = Math.max(0, Math.min(100, Number(percentage || 0)));
  const normalized = p / 100;

  // clear selection on all valves
  allValves.forEach((valve) => {
    valve.set("isSelected", false);
    if (valve.get("type") === "HandValve") {
      valve.open = valve.get("open");
    }
  });

  // map name -> model
  if (activeValveName === "CTRL Valve 1") {
    targetValveModel = controlValve1;
  } else if (activeValveName === "CTRL Valve 2") {
    targetValveModel = controlValve2;
  } else if (activeValveName === "CTRL Valve 3") {
    targetValveModel = controlValve3;
  } else if (activeValveName === "CTRL Valve 4") {
    targetValveModel = controlValve4;
  } else if (activeValveName === "CTRL Valve 5") {
    targetValveModel = controlValve5;
  }

  if (!targetValveModel) return;

  targetValveModel.set("isSelected", true);

  // If we should avoid blinking/animated liquid, pause or cancel the view animation
  try {
    const view = paper.findViewByModel(targetValveModel);
    if (opts.noBlink && view && view.liquidAnimation) {
      try {
        view.liquidAnimation.cancel && view.liquidAnimation.cancel();
      } catch (e) {
        try {
          view.liquidAnimation.pause && view.liquidAnimation.pause();
        } catch (e) {}
      }
      const [liquidEl] = view.findBySelector("liquid");
      if (liquidEl) {
        liquidEl.style.strokeDashoffset = "0";
      }
    }

    // Set the model value which will update the view
    if (targetValveModel.get("type") === "ControlValve") {
      targetValveModel.set("open", normalized);
    } else if (targetValveModel.get("type") === "HandValve") {
      targetValveModel.open = targetValveModel.get("open");
    }

    // If we paused the animation but noBlink is false, try resuming
    if (!opts.noBlink && view && view.liquidAnimation) {
      try {
        view.liquidAnimation.play && view.liquidAnimation.play();
      } catch (e) {}
    }
  } catch (err) {
    // fallback: just set the model
    if (targetValveModel.get("type") === "ControlValve") {
      targetValveModel.set("open", normalized);
    }
  }
};

// Backwards-compatible wrapper: original callDiagramSet signature
window.callDiagramSet = function (percentage, activeValveName, opts = {}) {
  window.setDiagramValveOpen(percentage, activeValveName, opts);
};

window.callDiagramSet(controlValve1.get("open") * 100, "CTRL Valve 1");

// ====================================================================
// Diagram-da ControlValve klik edildikdə sidebar-dakı elementi seç
// ====================================================================
paper.on("element:pointerclick", function (elementView) {
  const model = elementView.model;

  console.log("🖱️ Element klikləndi:", model.get("type")); // ✅ TEST

  // Yalnız ControlValve tipli elementlər üçün
  if (model.get("type") === "ControlValve") {
    const valveName = model.attr("label/text"); // Məs: "CTRL Valve 1"
    const currentOpen = model.get("open") * 100; // 0-1 → 0-100

    console.log("✅ Valve seçildi:", valveName, currentOpen + "%"); // ✅ TEST

    // Sidebar-dakı (parent window) elementi seç
    try {
      if (window.parent && window.parent !== window) {
        console.log("📤 Parent window-a göndərilir..."); // ✅ TEST

        if (typeof window.parent.selectValveFromDiagram === "function") {
          window.parent.selectValveFromDiagram(valveName, currentOpen);
          console.log("✅ Parent funksiya çağırıldı"); // ✅ TEST
        } else {
          console.error("❌ selectValveFromDiagram funksiyası tapılmadı");
        }
      } else {
        console.error("❌ Parent window mövcud deyil");
      }
    } catch (err) {
      console.error("❌ Parent window-a müraciət xətası:", err);
    }
  }
});
