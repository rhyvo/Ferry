---
title: PlayStation and Xbox controllers in games
tags: controller, gamepad, dualsense, dualshock, ps5, ps4, xbox, buttons wrong, scrambled buttons, controller not working, rumble, vibration, bluetooth
---
## Symptoms
A controller has missing or scrambled buttons in a game, or a game shows Xbox button icons for a PlayStation controller.

## Why
Most Windows games only understand Xbox controllers. Wine normally passes PlayStation controllers through as raw devices meant for games with their own PlayStation support, so other games get the buttons wrong.

## Fix in Ferry
- Ferry makes a DualSense or DualShock 4 show up as an Xbox controller by default, on every engine.
- Games that PCGamingWiki lists with both PlayStation controller support and PlayStation button icons get the real controller instead, so they show PlayStation icons. This needs Look up games online when needed (Settings ▸ General) and the controller connected before the game starts. It isn't used while buttons are remapped or Keyboard & Mouse mode is on, which work through the Xbox controller.
- If a game gets the buttons wrong, or shows Xbox icons though it has PlayStation ones, set PlayStation controllers in its settings to Xbox controller or PlayStation controller. Games that share a Windows environment share this while they run: quit the others first.
- Ferry also turns on rumble (vibration) over Bluetooth for a wireless DualSense or DualShock 4, on every engine. Without it, these controllers rumble only over USB.
- Ferry's Controller window (the controller button on the home page) draws the connected controller live, lets you rebind buttons, and has a Keyboard & Mouse mode for games that only take a keyboard and mouse. Save setups as named keybinds and load one before playing.

## What Ferry can't fix
Rebinding only works for games that read the controller as an Xbox controller (most do). The Controller window's changes aren't used for games with anti-cheat.
