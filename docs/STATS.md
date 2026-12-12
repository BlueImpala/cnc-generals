# Iron Front — Unit & Building Stats

_Generated from `data/` by `tools/stats_report.sh`. Do not edit by hand._

Starting money **5000**, oil per field **10000**, truck carries **100** per trip. Low power slows production to **50%**.

## Damage chart (% of weapon damage dealt to each armor type)

| Weapon type | Infantry | Light | Heavy | Building | Air |
| --- | --- | --- | --- | --- | --- |
| Bullet | 100% | 50% | 15% | 20% | 40% |
| Explosive | 45% | 100% | 100% | 100% | 80% |
| Fire | 160% | 60% | 20% | 80% | 0% |
| Anti Air | 50% | 40% | 15% | 10% | 150% |

## The Alliance

High-tech and expensive, with strong air power. Wins in the air and at range.

### Units

| Unit | Cost | Build s | Health | Armor | Speed | Sight | Built at | Weapon | DPS vs Inf / Light / Heavy / Bldg / Air |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Builder | 800 | 10 | 300 | light | 6 | 20 | Headquarters | — | — |
| Oil Truck | 600 | 8 | 400 | light | 6.5 | 18 | Oil Refinery | — | — |
| Marine | 150 | 5 | 120 | infantry | 4.5 | 18 | Barracks | Assault Rifle | 18 / 9 / 2.7 / 3.6 / 0 |
| Missile Trooper | 300 | 7 | 100 | infantry | 4.2 | 20 | Barracks | Missile Launcher | 7.2 / 16 / 16 / 16 / 12.8 |
| Hunter Tank | 900 | 12 | 480 | heavy | 8 | 22 | War Factory | 105mm Cannon | 10.1 / 22.5 / 22.5 / 22.5 / 0 |
| Rocket Artillery | 1200 | 15 | 250 | light | 6.5 | 20 | War Factory | Rocket Barrage | 11.6 / 25.7 / 25.7 / 25.7 / 0 |
| Attack Helicopter | 1400 | 16 | 350 | air | 14 | 26 | Helipad | Hellstrike Missiles | 18.4 / 40.9 / 40.9 / 40.9 / 0 |

### Buildings

| Building | Cost | Build s | Health | Power | Size (m) | Requires | Produces |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Headquarters | 2000 | 45 | 3000 | 0 | 12 × 12 | — | Builder |
| Power Plant | 600 | 12 | 1000 | +10 | 8 × 8 | Headquarters | — |
| Barracks | 500 | 12 | 1200 | -1 | 10 × 8 | Power Plant | Marine, Missile Trooper |
| Oil Refinery | 1200 | 18 | 1500 | -1 | 12 × 10 | Power Plant | Oil Truck |
| War Factory | 1600 | 24 | 2000 | -3 | 14 × 12 | Barracks, Oil Refinery | Hunter Tank, Rocket Artillery |
| Helipad | 1200 | 20 | 1200 | -2 | 10 × 10 | War Factory | Attack Helicopter |
| Missile Turret | 800 | 12 | 900 | -2 | 4 × 4 | Barracks | defense: Turret Missiles |

## The Federation

Big armies, heavy armor and artillery. Wins with armor and numbers.

### Units

| Unit | Cost | Build s | Health | Armor | Speed | Sight | Built at | Weapon | DPS vs Inf / Light / Heavy / Bldg / Air |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Builder | 800 | 10 | 350 | light | 5.5 | 20 | Headquarters | — | — |
| Oil Truck | 600 | 8 | 450 | light | 6 | 18 | Oil Refinery | — | — |
| Conscript | 100 | 4 | 100 | infantry | 4.5 | 17 | Barracks | Battle Rifle | 14 / 7 / 2.1 / 2.8 / 0 |
| Flame Trooper | 250 | 6 | 130 | infantry | 4.2 | 16 | Barracks | Flamethrower | 57.6 / 21.6 / 7.2 / 28.8 / 0 |
| Heavy Tank | 1000 | 14 | 620 | heavy | 6.5 | 21 | War Factory | 125mm Cannon | 10.4 / 23.1 / 23.1 / 23.1 / 0 |
| Siege Tank | 1300 | 16 | 340 | light | 5 | 20 | War Factory | Siege Cannon | 9 / 20 / 20 / 20 / 0 |
| Flak Truck | 700 | 10 | 300 | light | 7 | 24 | War Factory | Flak Cannon | 20 / 16 / 6 / 4 / 60 |

### Buildings

| Building | Cost | Build s | Health | Power | Size (m) | Requires | Produces |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Headquarters | 2000 | 45 | 3500 | 0 | 12 × 12 | — | Builder |
| Power Plant | 650 | 12 | 1200 | +10 | 8 × 8 | Headquarters | — |
| Barracks | 500 | 12 | 1400 | -1 | 10 × 8 | Power Plant | Conscript, Flame Trooper |
| Oil Refinery | 1200 | 18 | 1700 | -1 | 12 × 10 | Power Plant | Oil Truck |
| War Factory | 1500 | 24 | 2300 | -3 | 14 × 12 | Barracks, Oil Refinery | Heavy Tank, Siege Tank, Flak Truck |
| Bunker | 700 | 12 | 1500 | 0 | 5 × 5 | Barracks | defense: Heavy Machine Gun |

## Weapons

| Weapon | Type | Damage | Burst | Reload s | Range | Min range | Splash | Hits |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Hellstrike Missiles | explosive | 45 | 2 | 2.2 | 18 | — | — | ground |
| Missile Launcher | explosive | 40 | 1 | 2.5 | 18 | — | — | ground + air |
| Assault Rifle | bullet | 9 | 1 | 0.5 | 14 | — | — | ground |
| Rocket Barrage | explosive | 30 | 6 | 7 | 42 | 10 | 3.5 | ground |
| 105mm Cannon | explosive | 45 | 1 | 2 | 18 | — | — | ground |
| Turret Missiles | explosive | 40 | 2 | 1.8 | 24 | — | — | ground + air |
| Heavy Machine Gun | bullet | 12 | 1 | 0.25 | 20 | — | — | ground |
| Flak Cannon | anti_air | 14 | 1 | 0.35 | 22 | — | 1.5 | ground + air |
| Flamethrower | fire | 9 | 1 | 0.25 | 8 | — | 1.5 | ground |
| Battle Rifle | bullet | 7 | 1 | 0.5 | 13 | — | — | ground |
| Siege Cannon | explosive | 110 | 1 | 5.5 | 44 | 12 | 4.5 | ground |
| 125mm Cannon | explosive | 60 | 1 | 2.6 | 17 | — | — | ground |

## 1v1 matchups: seconds for the row unit to destroy the column unit

Lower is better for the row unit. `—` = can't damage it. Ignores range, movement and splash.

**The Alliance attacking The Federation**

|  | Conscript | Flame Trooper | Heavy Tank | Siege Tank | Flak Truck |
| --- | --- | --- | --- | --- | --- |
| **Marine** | 5.6 | 7.2 | 229.6 | 37.8 | 33.3 |
| **Missile Trooper** | 13.9 | 18.1 | 38.8 | 21.2 | 18.8 |
| **Hunter Tank** | 9.9 | 12.8 | 27.6 | 15.1 | 13.3 |
| **Rocket Artillery** | 8.6 | 11.2 | 24.1 | 13.2 | 11.7 |
| **Attack Helicopter** | 5.4 | 7.1 | 15.2 | 8.3 | 7.3 |

**The Federation attacking The Alliance**

|  | Marine | Missile Trooper | Hunter Tank | Rocket Artillery | Attack Helicopter |
| --- | --- | --- | --- | --- | --- |
| **Conscript** | 8.6 | 7.1 | 228.6 | 35.7 | — |
| **Flame Trooper** | 2.1 | 1.7 | 66.7 | 11.6 | — |
| **Heavy Tank** | 11.6 | 9.6 | 20.8 | 10.8 | — |
| **Siege Tank** | 13.3 | 11.1 | 24 | 12.5 | — |
| **Flak Truck** | 6 | 5 | 80 | 15.6 | 5.8 |

