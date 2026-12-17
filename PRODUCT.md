# Product

<!-- impeccable:product-schema 1 -->

## Platform

web

> Actual target: a Flutter **Windows desktop** application (`platform` has no desktop value). No phone layout ships.

## Stack

Flutter (Windows) for the operator app and the PLC simulator, Node.js 22 + Express + Socket.IO + SQLite for the
plant server, Siemens SCL for the PLC. Chosen by us on the owner's delegation; provider/http/socket.io follow the
owner's Traffic Light and PumpJack projects.

## Users

- **`user` (İstifadəçi)**: watches the plant. Cannot command anything.
- **`superuser` (Super istifadəçi)**: shift operator / engineer. Commands valves and pumps, edits the plant drawing.
- **`admin` (Admin)**: everything above, plus deleting, registering users, the activity log and PLC settings.

The three roles and their rights are deliberately the same as in the owner's Traffic Light and PumpJack systems.

## Product Purpose

Watch and remotely control the valves, pumps and pipelines of a plant from a PC in the plant network. Success: an
operator sees the true state of 20+ valves at a glance and can move any of them, and a new plant is brought online by
drawing it, not by writing new software.

## Positioning

One installation per plant, configured instead of programmed: devices are placed on the plan, their I/O addresses are
sent to the PLC, and the same PLC program serves every plant.

## Operating Context

- Each plant runs its own server on its own local network. No internet is required.
- The plant can be shown as a dark schematic plan or on a real map (offline Azerbaijan vector map).
- The PLC is the authority on state. The app shows what the PLC reports, never what was requested.
- Without hardware, the PLC simulator runs the same SCL source the real PLC gets.

## Capabilities and Constraints

- Language: Azerbaijani. 24-hour time, `2 okt 2026` dates.
- Registration: an admin creates users; the system generates a 12-digit temporary password that must be changed at
  first login. Repeated failed logins lock the source for an hour.
- Capacity of one PLC program: 64 valves, 32 pumps, 64 analog sensors.
- The diagram engine is our own package (`packages/axin`); no third-party diagram library.

## Brand Commitments

- Name: **ValveControl**.
- The owner wants beautiful, tidy colours and data that is understood at a glance.

## Evidence on Hand

- No real plant data, customers or photographs exist yet. Demo data must be labelled as demo.

## Product Principles

1. The PLC's reported state is the only state shown as fact.
2. Every command has a visible outcome: accepted, moving, done, or refused with a reason.
3. Configuration over programming.
4. Saturated colour is spent on state, not decoration.

## Accessibility & Inclusion

Colour is never the only carrier of state: shape, fill and text repeat it. Body text contrast is at least 4.5:1.
