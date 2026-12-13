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
| Missile Trooper | 250 | 7 | 100 | infantry | 4.2 | 20 | Barracks | Missile Launcher | 7.2 / 16 / 16 / 16 / 12.8 |
| Hunter Tank | 850 | 12 | 540 | heavy | 8 | 22 | War Factory | 105mm Cannon | 10.1 / 22.5 / 22.5 / 22.5 / 0 |
| Rocket Artillery | 1000 | 15 | 250 | light | 6.5 | 20 | War Factory | Rocket Barrage | 11.6 / 25.7 / 25.7 / 25.7 / 0 |
| Attack Helicopter | 1200 | 16 | 350 | air | 14 | 26 | Helipad | Hellstrike Missiles | 18.4 / 40.9 / 40.9 / 40.9 / 0 |

### Buildings

| Building | Cost | Build s | Health | Power | Size (m) | Requires | Produces |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Headquarters | 2000 | 45 | 3000 | 0 | 12 × 12 | — | Builder |
| Power Plant | 600 | 12 | 1000 | +10 | 8 × 8 | Headquarters | — |
| Barracks | 500 | 12 | 1200 | -1 | 10 × 8 | Power Plant | Marine, Missile Trooper |
| Oil Refinery | 1200 | 18 | 1500 | -1 | 12 × 10 | Power Plant | Oil Truck |
| War Factory | 1600 | 24 | 2000 | -3 | 14 × 12 | Barracks, Oil Refinery | Hunter Tank, Rocket Artillery |
| Helipad | 1200 | 20 | 1200 | -2 | 10 × 10 | War Factory | Attack Helicopter |
| Missile Turret | 650 | 12 | 900 | -2 | 4 × 4 | Barracks | defense: Turret Missiles |

## The Federation

Big armies, heavy armor and artillery. Wins with armor and numbers.

### Units

| Unit | Cost | Build s | Health | Armor | Speed | Sight | Built at | Weapon | DPS vs Inf / Light / Heavy / Bldg / Air |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Builder | 800 | 10 | 350 | light | 5.5 | 20 | Headquarters | — | — |
| Oil Truck | 600 | 8 | 450 | light | 6 | 18 | Oil Refinery | — | — |
| Conscript | 120 | 4 | 100 | infantry | 4.5 | 17 | Barracks | Battle Rifle | 14 / 7 / 2.1 / 2.8 / 0 |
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

## Rebels

Cheap, fast and sneaky: no power plants, technicals and RPG teams, hijackers that steal enemy vehicles, and tunnels to move troops unseen. Wins with speed and ambushes.

### Units

| Unit | Cost | Build s | Health | Armor | Speed | Sight | Built at | Weapon | DPS vs Inf / Light / Heavy / Bldg / Air |
| --- | --- | --- | --- | --- | --- | --- | --- | --- | --- |
| Worker Truck | 700 | 9 | 280 | light | 7 | 20 | Hideout | — | — |
| Scavenger Truck | 500 | 7 | 380 | light | 7 | 18 | Oil Pit | — | — |
| Militia | 100 | 4 | 90 | infantry | 5.2 | 18 | Training Camp | Old Rifle | 15.6 / 7.8 / 2.3 / 3.1 / 0 |
| RPG Team | 225 | 6 | 95 | infantry | 4.8 | 18 | Training Camp | RPG | 6 / 13.3 / 13.3 / 13.3 / 10.7 |
| Hijacker | 450 | 8 | 110 | infantry | 5.8 | 22 | Training Camp | — | — |
| Technical | 450 | 7 | 300 | light | 11 | 22 | Arms Dealer | Mounted MG | 36 / 18 / 5.4 / 7.2 / 0 |
| Quad Cannon | 750 | 10 | 380 | light | 8 | 24 | Arms Dealer | Quad Gun | 22.5 / 18 / 6.7 / 4.5 / 67.5 |

### Buildings

| Building | Cost | Build s | Health | Power | Size (m) | Requires | Produces |
| --- | --- | --- | --- | --- | --- | --- | --- |
| Hideout | 2000 | 45 | 2800 | 0 | 12 × 12 | — | Worker Truck |
| Training Camp | 450 | 10 | 1000 | 0 | 10 × 8 | Hideout | Militia, RPG Team, Hijacker |
| Oil Pit | 1000 | 16 | 1300 | 0 | 12 × 10 | Hideout | Scavenger Truck |
| Arms Dealer | 1400 | 20 | 1600 | 0 | 14 × 12 | Training Camp, Oil Pit | Technical, Quad Cannon |
| Tunnel Network | 800 | 12 | 900 | 0 | 7 × 7 | Training Camp | — |
| Rocket Nest | 600 | 10 | 800 | 0 | 5 × 5 | Training Camp | defense: Nest Rockets |
| Black Market | 1500 | 20 | 1000 | 0 | 10 × 8 | Arms Dealer | — |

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
| Airstrike Bomb | explosive | 200 | 1 | 1 | 100 | 1 | 5 | ground |
| Nest Rockets | explosive | 35 | 2 | 2 | 22 | — | — | ground + air |
| Quad Gun | anti_air | 9 | 1 | 0.2 | 21 | — | 1 | ground + air |
| Old Rifle | bullet | 7 | 1 | 0.45 | 13 | — | — | ground |
| RPG | explosive | 40 | 1 | 3 | 17 | — | — | ground + air |
| Mounted MG | bullet | 9 | 1 | 0.25 | 16 | — | — | ground |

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

**The Federation attacking Rebels**

|  | Militia | RPG Team | Technical | Quad Cannon |
| --- | --- | --- | --- | --- |
| **Conscript** | 6.4 | 6.8 | 42.9 | 54.3 |
| **Flame Trooper** | 1.6 | 1.6 | 13.9 | 17.6 |
| **Heavy Tank** | 8.7 | 9.1 | 13 | 16.5 |
| **Siege Tank** | 10 | 10.6 | 15 | 19 |
| **Flak Truck** | 4.5 | 4.8 | 18.7 | 23.7 |

**Rebels attacking The Alliance**

|  | Marine | Missile Trooper | Hunter Tank | Rocket Artillery | Attack Helicopter |
| --- | --- | --- | --- | --- | --- |
| **Militia** | 7.7 | 6.4 | 231.4 | 32.1 | — |
| **RPG Team** | 20 | 16.7 | 40.5 | 18.8 | 32.8 |
| **Technical** | 3.3 | 2.8 | 100 | 13.9 | — |
| **Quad Cannon** | 5.3 | 4.4 | 80 | 13.9 | 5.2 |

