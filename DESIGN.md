# ValveControl design system

World: **graphite instrument bench**. Near-black enamel, brushed brass for deliberate action, engraved nameplate
lettering, and colour saved for what the plant is doing. Direction by Codex, state colours strengthened afterwards so
open and closed read apart across a control room.

Mode: Operate. Scene: a dim control room, 24/7 shifts, 24-27" monitors; engineers on laptops.

## Colour

Source of truth: `packages/axin/lib/src/ax_theme.dart` (diagram) and `packages/vc_ui/lib/src/tokens.dart` (app).

| Token | Hex | Use |
|---|---|---|
| canvas | `#0E1213` | process plan, window background |
| surface1 | `#161B1C` | toolbars, navigation, tables |
| surface2 | `#1E2526` | inspector, menus, dialogs |
| surface3 | `#293133` | raised controls, fields, hover |
| hairline | `#2C3638` | 1px dividers |
| line | `#6E7F81` | control boundaries, strong edges |
| text | `#E9EDE9` | primary |
| text2 | `#B7C2C1` | secondary |
| text3 | `#94A2A3` | muted, never below 12px |
| brass | `#D3BC86` | primary action, current selection |
| brassHover | `#E3D0A2` | |
| onBrass | `#15191A` | text on brass |
| focus | `#E9EDE9` | 2px ring, 2px gap |

State, always paired with a shape and a word:

| State | Hex | Shape | Word |
|---|---|---|---|
| open / running | `#6CCB9F` | hollow ring / play triangle | Açıq / İşləyir |
| closed / stopped | `#8B999B` | solid square | Bağlı / Dayanıb |
| moving | `#86C5EA` | chevrons in the direction of travel | Açılır / Bağlanır |
| warning | `#F0A340` | triangle | Xəbərdarlıq |
| fault | `#F4716C` | octagon | Nasazlıq |
| offline | `#94A2A3` | dashed outline, broken link | Əlaqə yoxdur |
| local | `#C3AEDD` | hand | Yerli idarə |
| interlocked | `#D9A27A` | padlock | Kilidlənib |

Pipe media, two stops for the moving segments: water `#4E93AE → #A5D8E6`, steam `#8E9B9D → #D3DBDB`,
oil `#A2824A → #DDBE83`, gas `#86A05C → #C3D89A`, chemical `#B07A86 → #E2B4BD`. Empty pipe `#4A5759`.

## Type

- **Archivo** (variable, wdth 62-125, wght 100-900), bundled. Equipment tags and headings use width 112: the nameplate
  voice. Everything else uses width 100. Figures are tabular wherever a number can change.
- **JetBrains Mono** only for SCL source, register addresses and I/O addresses.
- Scale (logical px): 12 metadata, 13 table and controls, 14 body, 16 section, 20 page title, 32 the one selected
  measurement. Weights 400, 500, 600.

## Form

- Radius: 3 controls, 4 panels, 2 actuator corners. Spacing: 4 8 12 16 24 32. Dense row 36, control 34.
- Continuous toolbars, separators and one inspector. No card grids, no nested cards.
- Depth: menus and dialogs only, `0 12 32 rgba(0,0,0,.45)`.

## Motion

Hover 100ms, panels 160ms, `cubic-bezier(0.2,0,0,1)`. Alarms appear at once. Valve travel follows PLC feedback
linearly: no spring, no overshoot. Flow segments move only where flow is possible. Reduced motion keeps static arrows.

## Rules

- A request is never drawn as an achieved state; a pending command has its own mark.
- Unknown position is `—`, never 0%.
- Text never sits directly on map detail.
- Icons: one set, 1.5px stroke (`packages/vc_ui/lib/src/icons.dart`). No emoji, no mixed sets.
- Custom dropdowns, dialogs and pickers only; no native popups.
