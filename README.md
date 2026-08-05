# Forge_S1

About This Project This is a 2-week sprint project developed by a 10-person team from **Forge Game Dev** at Amrita School of Engineering, Bangalore. We created this prototype as a technical showcase to demonstrate our game development capabilities to incoming freshers during their orientation and the FORGE club introduction!

A foundational Godot 4 project demonstrating a complete top-down 2D action/RPG character controller, combat system, and procedural animations. This project provides a robust look at how we build top-down pixel art games with smooth movement, melee combat, rolling, spellcasting, and advanced animation techniques.

## Features

This template includes a fully animated character with a complete state machine governing its actions, alongside advanced enemy animation:

- **8-Directional Movement:** Smooth running and idle states mapping to all 8 cardinal and ordinal directions.
    
- **Combat System:**
    
    -  **Melee Attacks:** 8-directional melee attack animations mapped to a hitbox system.
        
    -  **Blocking/Shielding:** Directional shield blocking states (start, mid, up, down, diagonals).
        
    -  **Spellcasting:** 8-directional spell/special attack animations with placeholder projectile spawner logic.
        
- **Mobility:** 8-directional rolling/dodging mechanics for evasion.
    
- **Procedural Dragon Animations:** Instead of traditional frame-by-frame sprite sheets, the dragon features a dynamic, math-driven animation system. Its body and tail segments fluidly follow the head's trajectory using positional history and Inverse Kinematics (IK), resulting in organic, snake-like movement that adapts in real-time to its pathing.
    
- **Input Handling:** Pre-configured scenes for controller input prompts (A, B, X, Y, LB, Right Stick) utilizing the Kenney Input Prompts pixel asset pack.
    
- **Environment:** A basic dungeon tileset utilizing a tilemap for easy level design.
    
- **Test Dummy:** A basic scarecrow enemy/dummy to test hitboxes and combat mechanics, complete with idle, hit, and death animations.
    

## Running the Game

> Prerequisites You must have Godot Engine 4.7 installed, as the project uses features specific to this version.

### Steps

1. **Open in Godot:**
    
    - Open the Godot Project Manager.
        
    - Click **"Import"**.
        
    - Navigate to the project directory and select the `project.godot` file.
        
    - Click **"Import & Edit"**.
        
2. **Play:**
    
    - Press the Play button (`F5`) in the top right corner of the editor to run the default `main_menu.tscn`.
        

## Project Structure

A clean, organized project structure designed to be easily expandable:

```
Forge_S1/
├── assets/
│   ├── Dungeon Gathering Free Version/  # Environment tilesets
│   ├── With shadows/                    # Player character sprite sheets
│   ├── dummy sprite/                    # Scarecrow enemy sprites
│   └── kenney_input-prompts-pixel/      # Controller UI icons
├── scenes/
│   ├── Input_Buttons/                   # Reusable UI prompt scenes
│   ├── Maps/
│   │   └── Tutorial Scene.tscn          # Main testing environment
│   ├── UI/                              # User Interface elements
│   └── prefabs/
│       └── tutorial_FireBall.tscn       # Projectile example
└── scripts/
    ├── Player.gd                        # Core character controller
    ├── Tutorial.gd                      # Level-specific logic
    ├── HitBox.gd                        # Combat collision logic
    └── dummy.gd                         # Enemy behavior logic
```

## How It Works (Technical Overview)

> Under the Hood
> 
> - **Procedural Dragon Kinematics:** The dragon's movement script calculates the distance between connected body segments. When the head moves, trailing segments interpolate their position and rotation to follow the exact path of the segment ahead of them, creating a seamless slithering effect without needing hundreds of hand-drawn animation frames.
>     
> - **Animation System:** The core of the player character relies on a complex `AnimatedSprite2D` node (named `SpriteFrames_okyva` in the code) containing dozens of animation sequences (e.g., `run_d`, `run_ul`, `melee_r`, `roll_dr`).
>     
> - **State Management:** The `Player.gd` script handles transitioning the `AnimatedSprite2D` between these different states based on user input.
>     
> - **Tilemap:** The Tutorial Scene utilizes Godot 4.7's `TileMap` node with physics layers configured for basic wall collisions.
>     
> - **Hitboxes:** The project separates visual attacks from physics using a dedicated `HitBox.gd` system to detect collisions with enemies like the Scarecrow (`dummy.gd`).
>     
### Forge Game Dev Team:

Systems Design Team
- Adithya Oscar Khan (goldlego)
- Aryan Acharya Bijai (alkwdlwdl)
- Aneesh Sagar Reddy (Chimera418)
- Anish Koduganti (Anish0702)
- Krishna Karthik Pathri (ddarkns)
- Atharv Babu (MrValmeeki)
- Praneeth Singh (chpraneeth994)
 
Arts Team
- V Vishal Manikanta (OrewaZoro-spark)
- Charita B (charitab-builds)
- Saket Rahul Bakshi (kanhanimbus)
- Shreyas Seshan (shreyasseshan-cell)

- Custom Dragon Sprites & User Interface Elements by arts team
### Externally sourced assets:

- **Dungeon Environment:** _Dungeon Gathering_ by SnowHex

- **Character Sprites:** _HD 8-Directional top-down character pack 1_ by SmallScaleInt

- **Scarecrow Dummy:** _Scarecrow 2D Pixel art Mob_ by Lukeiz

- **Input Prompts:** _Input Prompts Pixel 16x16_ by Kenney

- **Music:** _8 - BIT Fantasy & Adventure Music Pack_ by xDeviruchi

- **End Credits:** _What I've Done_ by Linkin Park

_Created with Godot 4.7 by Amrita School of Engineering, Bangalore._
