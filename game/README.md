# When I Wake Up

A first-person dreamcore exploration game made in Godot 4.7.
The player wakes on a swing under the clouds, wanders through floating islands built from childhood playground memories, and finally "wakes up" in a bedroom — only to find the door opens onto a cliff.

**Play in the browser:** https://ihaterainyday.itch.io/when-i-wake-up

Muyang Tong · Design for Performance and Interaction, The Bartlett School of Architecture, UCL

## What's in this repository

This repository contains the **code only**.

| Folder | Contents |
|---|---|
| `scripts/` | Game logic in GDScript: stage system and scene transitions (`main.gd`), first-person player (`player.gd`), title screen, maze minimap |
| `minigame/` | The pixel mini-game played on the CRT computer |
| `shaders/` | 28 custom shaders: stylised toon lighting, grass, sky, water, bubbles, clouds, CRT screen, film post-processing, whale swimming |

3D models, textures and audio are **not included**: many of them are third-party assets whose licences do not allow redistribution. Because of this, the project will not run from this repository alone; the playable version is on itch.io.

## Controls

WASD to move · Shift to run · hold left mouse button to look around · click to interact · Space to jump down · E to climb

## Tools

Godot 4.7 (Compatibility renderer, Web export) · Blender · GDScript

AI was used as part of the workflow: Claude (Anthropic) assisted with writing GDScript and shaders and with Blender modelling via the Blender MCP.
