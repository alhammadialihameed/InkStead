// SPDX-License-Identifier: GPL-3.0-or-later

import { GraphFeature, GraphPlot, GraphPoint, MathAbilities } from 'libinkstead_ohos.so';
import { Json } from '../canvas/CanvasObjects';
import { handwritingInk, HandwritingPreview } from './MathHandwriting';
import { edges } from '../common/Format';
import { DEFAULT_COLOR_MODE, inkColors } from '../design/Theme';
import { FontWeights, Radius, Size, Spacing, ThemeColors, TypeSize } from '../design/Tokens';
import {
  drawGraph,
  formatNumber,
  GRAPH_COLORS,
  graphBase,
  graphFeatures,
  GraphFields,
  GraphLook,
  GraphParam,
  graphParameters,
  graphPlot,
  GraphSeries,
  graphTrace,
  graphX,
  graphY,
  mathAbilities,
  mathDisplay,
  MathError,
  mathEvaluate,
  mathLatex,
  MathOutcome,
  MathPrefs,
  mathSolve,
  SOLVE_FROM,
  SOLVE_TO,
  tickText,
  viewX,
  viewY
} from './MathModel';
import { aiTextMenu } from '../ai/AiTextMenu';
import { InkSlider, InkSwitch } from 'inkdesign';

// The math sheet (AUD-18) and the graph sheet (AUD-19) of the notebook editor. Formulas are read
// and shown left to right in every language.

function failureText(e: MathError): Resource {
  switch (e.code) {
    case 'undefined':
      return $r('app.string.math_undefined');
    case 'no-solution':
      return $r('app.string.math_no_solution');
    case 'always-true':
      return $r('app.string.math_always_true');
    case 'unknowns':
      return $r('app.string.math_has_unknowns');
    case 'too-many-unknowns':
      return $r('app.string.math_one_unknown');
    case 'no-unknown':
      return $r('app.string.math_nothing_to_solve');
    case 'unsupported':
      return $r('app.string.math_unsupported');
    default:
      // The parser's detail names the place in the formula; it is English.
      return e.detail.length > 0 ? $r('app.string.math_check_formula_detail', e.detail) :
        $r('app.string.math_check_formula');
  }
}

function featureLabel(kind: string): Resource {
  switch (kind) {
    case 'zero':
      return $r('app.string.math_zero');
    case 'minimum':
      return $r('app.string.math_minimum');
    case 'maximum':
      return $r('app.string.math_maximum');
    default:
      return $r('app.string.math_crossing');
  }
}

/** "(x, y)", with a semicolon between when the decimal separator is a comma. */
function coordinates(x: number, y: number): string {
  const between = MathPrefs.separator() === '.' ? ', ' : '; ';
  return `(${formatNumber(x)}${between}${formatNumber(y)})`;
}

/**
 * The math sheet: the formula read from a selection, typed, or of a formula object, with its
 * display text and LaTeX, and Evaluate, Solve, Graph, Copy LaTeX and Insert as formula.
 */
@Component
export struct MathSheet {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  /** The formula to start with; it changes when the recognizer answers. */
  @Prop @Watch('onInitial') initial: string = '';
  /** Save formula instead of Insert as formula. */
  @Prop editing: boolean = false;
  /** The recognizer is still reading the selection. */
  @Prop reading: boolean = false;
  /** Other readings, best first. */
  @Prop candidates: string[] = [];
  /** The text recognizer read it (no math model). */
  @Prop fromText: boolean = false;
  /** Nothing could be read. */
  @Prop notRead: boolean = false;
  /** The outlines of the handwriting it reads, in page pt; empty for a typed formula (T1, T3, #171). */
  @Prop handwriting: number[][] = [];
  @State formula: string = '';
  @State outcome: MathOutcome | undefined = undefined;
  @State decimals: number = 4;
  @State degrees: boolean = false;
  onInsert: (latex: string) => void = () => {
  };
  onGraph: (formula: string) => void = () => {
  };
  onCopy: (latex: string) => void = () => {
  };
  onClose: () => void = () => {
  };

  aboutToAppear(): void {
    this.formula = this.initial;
    this.decimals = MathPrefs.decimals;
    this.degrees = MathPrefs.degrees;
  }

  onInitial(): void {
    this.formula = this.initial;
    this.outcome = undefined;
  }

  build() {
    Scroll() {
      Column({ space: Spacing.s3 }) {
        Row({ space: Spacing.s2 }) {
          Text($r('app.string.math_formula'))
            .fontSize(TypeSize.title)
            .fontWeight(FontWeights.headline)
            .fontColor(this.c().onSurface)
            .layoutWeight(1)
          Button($r('app.string.cancel'))
            .fontColor(this.c().accent)
            .backgroundColor(Color.Transparent)
            .onClick(() => this.onClose())
          Button(this.editing ? $r('app.string.math_save_formula') : $r('app.string.math_insert_as_formula'))
            .enabled(this.latex().length > 0)
            .backgroundColor(this.c().accent)
            .fontColor(this.c().onAccent)
            .onClick(() => {
              const l = this.latex();
              if (l.length > 0) {
                this.onInsert(l);
              }
            })
            .id('mathInsert')
        }
        .width('100%')

        if (this.handwriting.length > 0) {
          HandwritingPreview({
            outlines: this.handwriting,
            ink: handwritingInk(this.c()),
            maxWidth: 480
          })
        }
        if (this.reading) {
          Row({ space: Spacing.s2 }) {
            LoadingProgress().width(20).height(20).color(this.c().accent)
            Text($r('app.string.math_reading'))
              .fontSize(TypeSize.subhead)
              .fontColor(this.c().onSurfaceMuted)
          }
        }
        if (this.notRead) {
          Text($r('app.string.math_not_read'))
            .fontSize(TypeSize.subhead)
            .fontColor(this.c().onSurfaceMuted)
        } else if (this.fromText && this.formula.length > 0) {
          Text($r('app.string.math_from_text'))
            .fontSize(TypeSize.footnote)
            .fontColor(this.c().onSurfaceMuted)
        }

        TextInput({ text: this.formula, placeholder: $r('app.string.math_type_formula') })
          .editMenuOptions(aiTextMenu())
          .fontFamily('monospace')
          .fontColor(this.c().onSurface)
          .placeholderColor(this.c().onSurfaceMuted)
          .backgroundColor(this.c().surfaceSunken)
          .direction(Direction.Ltr)
          .onChange((value: string) => {
            this.formula = value;
            this.outcome = undefined;
          })
          .id('mathFormula')

        if (this.latex().length > 0) {
          Text(mathDisplay(this.formula.trim()))
            .fontFamily('serif')
            .fontSize(TypeSize.mdH2)
            .fontColor(this.c().onSurface)
            .direction(Direction.Ltr)
            .width('100%')
          Text(this.latex())
            .fontFamily('monospace')
            .fontSize(TypeSize.footnote)
            .fontColor(this.c().onSurfaceMuted)
            .direction(Direction.Ltr)
            .copyOption(CopyOptions.LocalDevice)
            .width('100%')
        } else if (this.parseError() !== undefined) {
          Text(failureText(this.parseError() as MathError))
            .fontSize(TypeSize.footnote)
            .fontColor(this.c().danger)
            .width('100%')
        }

        if (this.others().length > 0) {
          Text($r('app.string.math_other_readings'))
            .fontSize(TypeSize.footnote)
            .fontWeight(FontWeights.caption)
            .fontColor(this.c().onSurfaceMuted)
          Row({ space: Spacing.s2 }) {
            ForEach(this.others(), (c: string) => {
              Button(mathDisplay(c))
                .fontFamily('serif')
                .fontColor(this.c().onSurface)
                .backgroundColor(this.c().surfaceSunken)
                .onClick(() => {
                  this.formula = c;
                  this.outcome = undefined;
                })
            }, (c: string) => c)
          }
          .direction(Direction.Ltr)
        }

        Flex({ wrap: FlexWrap.Wrap }) {
          if (this.abilities().evaluate) {
            Button($r('app.string.math_evaluate'))
              .fontSize(TypeSize.subhead)
              .fontColor(this.c().accent)
              .backgroundColor(this.c().surfaceSunken)
              .height(Size.hitTarget)
              .margin({ right: Spacing.s2, bottom: Spacing.s2 })
              .id('mathEvaluate')
              .onClick(() => {
                this.outcome = mathEvaluate(this.formula.trim());
              })
          }
          if (this.abilities().solve && this.abilities().unknowns.length > 0) {
            Button($r('app.string.math_solve_for', this.abilities().unknowns[0]))
              .fontSize(TypeSize.subhead)
              .fontColor(this.c().accent)
              .backgroundColor(this.c().surfaceSunken)
              .height(Size.hitTarget)
              .margin({ right: Spacing.s2, bottom: Spacing.s2 })
              .id('mathSolve')
              .onClick(() => {
                this.outcome = mathSolve(this.formula.trim());
              })
          }
          if (this.abilities().graph) {
            Button($r('app.string.math_graph'))
              .fontSize(TypeSize.subhead)
              .fontColor(this.c().accent)
              .backgroundColor(this.c().surfaceSunken)
              .height(Size.hitTarget)
              .margin({ right: Spacing.s2, bottom: Spacing.s2 })
              .id('mathGraph')
              .onClick(() => this.onGraph(this.formula.trim()))
          }
          if (this.latex().length > 0) {
            Button($r('app.string.math_copy_latex'))
              .fontSize(TypeSize.subhead)
              .fontColor(this.c().accent)
              .backgroundColor(this.c().surfaceSunken)
              .height(Size.hitTarget)
              .margin({ right: Spacing.s2, bottom: Spacing.s2 })
              .id('mathCopy')
              .onClick(() => this.onCopy(this.latex()))
          }
        }

        if (this.outcome !== undefined) {
          Column({ space: Spacing.s1 }) {
            if (this.outcomeKind() === 'failed') {
              Text(this.outcomeError())
                .fontSize(TypeSize.body)
                .fontColor(this.c().danger)
            } else if (this.outcomeKind() === 'answer') {
              Text(`= ${this.outcome?.text ?? ''}`)
                .fontSize(TypeSize.title)
                .fontColor(this.c().onSurface)
            } else {
              if (this.outcomeTexts().length === 0) {
                Text($r('app.string.math_no_solution'))
                  .fontSize(TypeSize.body)
                  .fontColor(this.c().onSurface)
              }
              ForEach(this.outcomeTexts(), (t: string) => {
                Text(t)
                  .fontSize(TypeSize.title)
                  .fontColor(this.c().onSurface)
              }, (t: string) => t)
              if (this.outcome?.exact === false && this.outcomeTexts().length > 0) {
                Text($r('app.string.math_found_between', tickText(SOLVE_FROM, MathPrefs.separator()),
                  tickText(SOLVE_TO, MathPrefs.separator())))
                  .fontSize(TypeSize.footnote)
                  .fontColor(this.c().onSurfaceMuted)
              }
            }
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
          .direction(Direction.Ltr)
          .padding(Spacing.s3)
          .borderRadius(Radius.m)
          .backgroundColor(this.c().surfaceSunken)
        }

        Row({ space: Spacing.s2 }) {
          Text($r('app.string.math_decimals', this.decimals))
            .fontSize(TypeSize.subhead)
            .fontColor(this.c().onSurface)
          Button('−')
            .enabled(this.decimals > 0)
            .fontColor(this.c().accent)
            .backgroundColor(Color.Transparent)
            .onClick(() => this.setDecimals(this.decimals - 1))
          Button('+')
            .enabled(this.decimals < 10)
            .fontColor(this.c().accent)
            .backgroundColor(Color.Transparent)
            .onClick(() => this.setDecimals(this.decimals + 1))
        }
        Row({ space: Spacing.s2 }) {
          this.angleChip($r('app.string.math_radians'), false)
          this.angleChip($r('app.string.math_degrees'), true)
        }
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .padding(Spacing.s4)
    }
    .width('100%')
    .scrollBar(BarState.Off)
  }

  @Builder
  angleChip(label: Resource, degrees: boolean) {
    Text(label)
      .fontSize(TypeSize.footnote)
      .fontWeight(FontWeights.caption)
      .fontColor(this.degrees === degrees ? this.c().onAccentContainer : this.c().onSurface)
      .padding(edges(Spacing.s3, Spacing.s3, Spacing.s1 + 2, Spacing.s1 + 2))
      .borderRadius(Radius.full)
      .backgroundColor(this.degrees === degrees ? this.c().accentContainer : this.c().surfaceSunken)
      .onClick(() => {
        this.degrees = degrees;
        MathPrefs.save(this.decimals, degrees);
        this.outcome = undefined;
      })
  }

  private outcomeKind(): string {
    return this.outcome?.kind ?? '';
  }

  private outcomeTexts(): string[] {
    const o = this.outcome;
    return o === undefined ? [] : o.texts.map((t: string) => `${o.variable} = ${t}`);
  }

  private outcomeError(): Resource {
    const e = this.outcome?.error;
    return e === undefined ? $r('app.string.math_check_formula') : failureText(e);
  }

  private setDecimals(n: number): void {
    this.decimals = n;
    MathPrefs.save(n, this.degrees);
    this.outcome = undefined;
  }

  private latex(): string {
    const f = this.formula.trim();
    if (f.length === 0) {
      return '';
    }
    try {
      const r = mathLatex(f);
      return typeof r === 'string' ? r as string : '';
    } catch (e) {
      return '';
    }
  }

  private parseError(): MathError | undefined {
    const f = this.formula.trim();
    if (f.length === 0) {
      return undefined;
    }
    try {
      const r = mathLatex(f);
      return typeof r === 'string' ? undefined : r as MathError;
    } catch (e) {
      return undefined;
    }
  }

  private abilities(): MathAbilities {
    return mathAbilities(this.formula.trim());
  }

  private others(): string[] {
    return this.candidates.filter((c: string) => c !== this.formula).slice(0, 2);
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}

/** A function line with an id, so the list keeps each input while the text changes. */
class SeriesRow {
  id: number;
  index: number;

  constructor(id: number, index: number) {
    this.id = id;
    this.index = index;
  }
}

/**
 * The graph sheet: the plot (drag to pan, pinch to zoom, tap a curve for its nearest point), one
 * function per line, sliders for parameters, grid, equal scale and marked points. Nothing changes
 * on the page until Save.
 */
@Component
export struct GraphSheet {
  @StorageProp('inkstead.colorMode') colorMode: number = DEFAULT_COLOR_MODE;
  /** The graph object's JSON when the sheet opens. */
  @Prop objectJson: string = '';
  @State fields: GraphFields = new GraphFields();
  @State rows: SeriesRow[] = [];
  @State showFeatures: boolean = false;
  @State traced: boolean = false;
  @State traceX: number = 0;
  @State traceY: number = 0;
  onSave: (patch: string) => void = () => {
  };
  onClose: () => void = () => {
  };
  private base: Json = {};
  private nextId: number = 0;
  private ctx: CanvasRenderingContext2D = new CanvasRenderingContext2D(new RenderingContextSettings(true));
  private cw: number = 0;
  private ch: number = 0;
  private gestureStart: GraphFields | undefined = undefined;
  private plotNow: GraphPlot | undefined = undefined;

  aboutToAppear(): void {
    this.base = graphBase(this.objectJson);
    const f = GraphFields.of(this.objectJson);
    if (f.series.length === 0) {
      const s = new GraphSeries();
      f.series.push(s);
    }
    this.fields = f;
    this.rows = f.series.map((s: GraphSeries, i: number) => new SeriesRow(this.nextId++, i));
  }

  build() {
    Scroll() {
      Column({ space: Spacing.s3 }) {
        Row({ space: Spacing.s2 }) {
          Text($r('app.string.math_graph'))
            .fontSize(TypeSize.title)
            .fontWeight(FontWeights.headline)
            .fontColor(this.c().onSurface)
            .layoutWeight(1)
          Button($r('app.string.cancel'))
            .fontColor(this.c().accent)
            .backgroundColor(Color.Transparent)
            .onClick(() => this.onClose())
          Button($r('app.string.math_save_graph'))
            .backgroundColor(this.c().accent)
            .fontColor(this.c().onAccent)
            .onClick(() => this.onSave(this.fields.patch()))
            .id('graphSave')
        }
        .width('100%')

        Canvas(this.ctx)
          .width('100%')
          .height(300)
          .borderRadius(Radius.m)
          .border({ width: 1, color: this.c().outline })
          .backgroundColor(this.c().surfaceRaised)
          .direction(Direction.Ltr)
          .onReady(() => this.redraw())
          .onAreaChange((oldArea: Area, newArea: Area) => {
            this.cw = newArea.width as number;
            this.ch = newArea.height as number;
            this.redraw();
          })
          .gesture(
            PanGesture({ distance: 4 })
              .onActionStart(() => {
                this.gestureStart = this.fields;
              })
              .onActionUpdate((e: GestureEvent) => this.pan(e.offsetX, e.offsetY))
              .onActionEnd(() => {
                this.gestureStart = undefined;
              })
          )
          .parallelGesture(
            PinchGesture()
              .onActionStart(() => {
                this.gestureStart = this.fields;
              })
              .onActionUpdate((e: GestureEvent) => this.zoom(e.scale))
              .onActionEnd(() => {
                this.gestureStart = undefined;
              })
          )
          .onClick((e: ClickEvent) => this.trace(e.x, e.y))
          .id('graphCanvas')
        Text($r('app.string.math_graph_help'))
          .fontSize(TypeSize.footnote)
          .fontColor(this.c().onSurfaceMuted)

        Text($r('app.string.math_functions'))
          .fontSize(TypeSize.footnote)
          .fontWeight(FontWeights.caption)
          .fontColor(this.c().onSurfaceMuted)
        ForEach(this.rows, (row: SeriesRow) => {
          Column({ space: 2 }) {
            Row({ space: Spacing.s2 }) {
              Circle()
                .width(12)
                .height(12)
                .fill(this.seriesColor(row.index))
              TextInput({ text: this.seriesExpr(row.index), placeholder: $r('app.string.math_series_hint') })
                .editMenuOptions(aiTextMenu())
                .fontFamily('monospace')
                .fontColor(this.c().onSurface)
                .placeholderColor(this.c().onSurfaceMuted)
                .backgroundColor(this.c().surfaceSunken)
                .layoutWeight(1)
                .onChange((value: string) => this.setExpr(row.id, value))
                .id(`graphSeries-${row.index}`)
              Button($r('app.string.math_remove_function'))
                .fontSize(TypeSize.footnote)
                .fontColor(this.c().onSurfaceMuted)
                .backgroundColor(Color.Transparent)
                .onClick(() => this.removeSeries(row.id))
            }
            .width('100%')
            if (this.seriesError(row.id).length > 0) {
              Text(this.seriesError(row.id))
                .fontSize(TypeSize.footnote)
                .fontColor(this.c().danger)
            }
          }
          .width('100%')
          .alignItems(HorizontalAlign.Start)
          .direction(Direction.Ltr)
        }, (row: SeriesRow) => `${row.id}`)
        Button($r('app.string.math_add_function'))
          .fontColor(this.c().accent)
          .backgroundColor(Color.Transparent)
          .onClick(() => this.addSeries())

        if (this.fields.params.length > 0) {
          Text($r('app.string.math_sliders'))
            .fontSize(TypeSize.footnote)
            .fontWeight(FontWeights.caption)
            .fontColor(this.c().onSurfaceMuted)
          ForEach(this.fields.params, (p: GraphParam) => {
            Column({ space: 2 }) {
              Text(this.paramLabel(p.name))
                .fontSize(TypeSize.subhead)
                .fontColor(this.c().onSurface)
              InkSlider({
                value: p.value,
                min: p.min,
                max: Math.max(p.max, p.min + 1e-6),
                step: (p.max - p.min) / 200,
                label: this.paramLabel(p.name),
                controlId: `graphSlider-${p.name}`,
                onValue: (value: number) => this.setParam(p.name, value)
              })
            }
            .width('100%')
            .alignItems(HorizontalAlign.Start)
            .direction(Direction.Ltr)
          }, (p: GraphParam) => p.name)
        }

        this.toggle($r('app.string.math_grid'), this.fields.grid, (on: boolean) => {
          const f = this.fields.copy();
          f.grid = on;
          this.update(f);
        })
        this.toggle($r('app.string.math_equal_scale'), this.fields.equal, (on: boolean) => {
          const f = this.fields.copy();
          f.equal = on;
          this.update(f);
        })
        this.toggle($r('app.string.math_mark_points'), this.showFeatures, (on: boolean) => {
          this.showFeatures = on;
          this.redraw();
        })
        Button($r('app.string.math_reset_view'))
          .fontColor(this.c().accent)
          .backgroundColor(Color.Transparent)
          .onClick(() => {
            const f = this.fields.copy();
            f.xmin = -10;
            f.xmax = 10;
            f.ymin = NaN;
            f.ymax = NaN;
            this.update(f);
          })

        if (this.showFeatures) {
          if (this.features().length === 0) {
            Text($r('app.string.math_nothing_to_mark'))
              .fontSize(TypeSize.subhead)
              .fontColor(this.c().onSurfaceMuted)
          }
          ForEach(this.features(), (f: GraphFeature, i: number) => {
            Row() {
              Text(featureLabel(f.kind))
                .fontSize(TypeSize.subhead)
                .fontColor(this.c().onSurface)
                .layoutWeight(1)
              Text(coordinates(f.x, f.y))
                .fontSize(TypeSize.subhead)
                .fontColor(this.c().onSurfaceMuted)
                .direction(Direction.Ltr)
            }
            .width('100%')
            .onClick(() => {
              this.traced = true;
              this.traceX = f.x;
              this.traceY = f.y;
              this.redraw();
            })
          }, (f: GraphFeature, i: number) => `${i}|${f.kind}|${f.x}|${f.y}`)
        }
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .padding(Spacing.s4)
    }
    .width('100%')
    .scrollBar(BarState.Off)
  }

  @Builder
  toggle(label: Resource, on: boolean, change: (on: boolean) => void) {
    Row() {
      Text(label)
        .fontSize(TypeSize.body)
        .fontColor(this.c().onSurface)
        .layoutWeight(1)
      InkSwitch({
        isOn: on,
        label: label,
        onToggle: (value: boolean) => change(value)
      })
    }
    .width('100%')
    .height(Size.hitTarget)
  }

  private json(): string {
    return this.fields.json(this.base);
  }

  private update(f: GraphFields): void {
    this.fields = f;
    this.traced = false;
    this.redraw();
  }

  private indexOfRow(id: number): number {
    return this.rows.findIndex((r: SeriesRow) => r.id === id);
  }

  private seriesExpr(index: number): string {
    return index < this.fields.series.length ? this.fields.series[index].expr : '';
  }

  private seriesColor(index: number): string {
    return index < this.fields.series.length ? this.fields.series[index].color : GRAPH_COLORS[0];
  }

  private seriesError(id: number): string {
    const i = this.indexOfRow(id);
    if (i < 0 || i >= this.fields.series.length || this.fields.series[i].expr.trim().length === 0) {
      return '';
    }
    const p = graphPlot(this.json(), 64, 64);
    if (p === undefined || i >= p.curves.length) {
      return '';
    }
    const e = p.curves[i].error;
    return e === undefined || e === null ? '' : e;
  }

  private setExpr(id: number, value: string): void {
    const i = this.indexOfRow(id);
    if (i < 0) {
      return;
    }
    const f = this.fields.copy();
    f.series[i].expr = value;
    this.update(this.withSliders(f));
  }

  private addSeries(): void {
    const f = this.fields.copy();
    const s = new GraphSeries();
    s.color = GRAPH_COLORS[f.series.length % GRAPH_COLORS.length];
    f.series.push(s);
    this.rows = this.rows.concat([new SeriesRow(this.nextId++, f.series.length - 1)]);
    this.update(f);
  }

  private removeSeries(id: number): void {
    const i = this.indexOfRow(id);
    if (i < 0) {
      return;
    }
    const f = this.fields.copy();
    f.series.splice(i, 1);
    const rows = this.rows.filter((r: SeriesRow) => r.id !== id);
    this.rows = rows.map((r: SeriesRow, k: number) => new SeriesRow(r.id, k));
    this.update(this.withSliders(f));
  }

  /** Sliders for the parameters the functions use now. */
  private withSliders(f: GraphFields): GraphFields {
    const next = f.withParameters(graphParameters(f.series.map((s: GraphSeries) => s.expr)));
    return next.sameParams(f) ? f : next;
  }

  private paramLabel(name: string): string {
    const p = this.fields.params.find((q: GraphParam) => q.name === name);
    return p === undefined ? name : `${name} = ${formatNumber(p.value)}`;
  }

  private setParam(name: string, value: number): void {
    const f = this.fields.copy();
    const p = f.params.find((q: GraphParam) => q.name === name);
    if (p === undefined) {
      return;
    }
    p.value = value;
    this.update(f);
  }

  private features(): GraphFeature[] {
    return graphFeatures(this.json());
  }

  private pan(offsetX: number, offsetY: number): void {
    const start = this.gestureStart;
    const p = this.plotNow;
    if (start === undefined || p === undefined || this.cw <= 0 || this.ch <= 0) {
      return;
    }
    this.update(start.panned(-offsetX / this.cw, offsetY / this.ch, p.ymin, p.ymax));
  }

  private zoom(scale: number): void {
    const start = this.gestureStart;
    const p = this.plotNow;
    if (start === undefined || p === undefined) {
      return;
    }
    this.update(start.zoomed(scale, p.ymin, p.ymax));
  }

  /** The nearest point of the curve closest to the tap, within 32 vp. */
  private trace(x: number, y: number): void {
    const p = this.plotNow;
    if (p === undefined) {
      return;
    }
    const gx = graphX(p, x, this.cw);
    const gy = graphY(p, y, this.ch);
    let best: GraphPoint | undefined = undefined;
    let bestD = 32;
    const json = this.json();
    for (let i = 0; i < this.fields.series.length; i++) {
      const q = graphTrace(json, i, gx, gy);
      if (q === null) {
        continue;
      }
      const d = Math.hypot(viewX(p, q.x, this.cw) - x, viewY(p, q.y, this.ch) - y);
      if (d < bestD) {
        bestD = d;
        best = q;
      }
    }
    if (best === undefined) {
      this.traced = false;
    } else {
      this.traced = true;
      this.traceX = best.x;
      this.traceY = best.y;
    }
    this.redraw();
  }

  private redraw(): void {
    const ctx = this.ctx;
    const w = this.cw;
    const h = this.ch;
    if (w <= 0 || h <= 0) {
      return;
    }
    ctx.clearRect(0, 0, w, h);
    const p = graphPlot(this.json(), w, h);
    this.plotNow = p;
    if (p === undefined) {
      return;
    }
    const look = new GraphLook();
    look.background = this.c().surfaceRaised;
    look.grid = this.c().outline;
    look.axis = this.c().onSurfaceMuted;
    look.label = this.c().onSurfaceMuted;
    look.showGrid = this.fields.grid;
    look.fontSize = 11;
    look.hair = 1;
    drawGraph(ctx, p, 0, 0, w, h, look, MathPrefs.separator());
    if (this.showFeatures) {
      ctx.strokeStyle = this.c().onSurface;
      ctx.lineWidth = 2;
      for (const f of graphFeatures(this.json())) {
        ctx.beginPath();
        ctx.arc(viewX(p, f.x, w), viewY(p, f.y, h), 5, 0, Math.PI * 2);
        ctx.stroke();
      }
    }
    if (this.traced) {
      const tx = viewX(p, this.traceX, w);
      const ty = viewY(p, this.traceY, h);
      ctx.fillStyle = this.c().accent;
      ctx.beginPath();
      ctx.arc(tx, ty, 5, 0, Math.PI * 2);
      ctx.fill();
      const label = coordinates(this.traceX, this.traceY);
      ctx.font = '12px sans-serif';
      ctx.direction = 'ltr';
      ctx.textBaseline = 'bottom';
      const tw = ctx.measureText(label).width;
      const lx = Math.max(4, Math.min(w - tw - 4, tx + 8));
      const ly = ty - 8 - 14 < 0 ? ty + 8 + 14 : ty - 8;
      ctx.fillStyle = this.c().surfaceRaised;
      ctx.fillRect(lx - 4, ly - 16, tw + 8, 18);
      ctx.fillStyle = this.c().onSurface;
      ctx.fillText(label, lx, ly);
    }
  }

  private c(): ThemeColors {
    return inkColors(this.colorMode);
  }
}
