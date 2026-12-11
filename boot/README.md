# boot/ — fichiers de démarrage Raspberry Pi

Ce dossier contient les **modèles** de fichiers de démarrage. Les copies
réellement utilisées sont générées dans `output/` par
`image-builder/build-image.sh`, avec les PARTUUID substitués.

## Règle absolue

Chaque modèle de Raspberry Pi a sa propre combinaison de fichiers. Il n'existe
**aucun** jeu de démarrage commun :

| Fichier | Pi 4B (BCM2711) | Pi 5 (BCM2712) |
|---|---|---|
| firmware GPU | `start4.elf` + `fixup4.dat` | `start5.elf` |
| premier étage | `bootcode.bin` (ignoré, en EEPROM) | aucun (EEPROM) |
| noyau | `kernel8.img` | `kernel_2712.img` |
| device tree | `bcm2711-rpi-4-b.dtb` | `bcm2712-rpi-5-b.dtb` |
| overlays | `overlays/*.dtbo` | `overlays/*.dtbo` |

## Fichiers

| Fichier | Rôle |
|---|---|
| `config.txt.rpi4` | `config.txt` pour Pi 4 / 400 / CM4 |
| `config.txt.rpi5` | `config.txt` pour Pi 5 |
| `cmdline.txt.tmpl` | ligne de commande noyau, avec `{{ROOT_PARTUUID}}` |

## Chaîne de démarrage réelle

```
EEPROM (Pi 4/5)
   └─> startX.elf  (firmware GPU, dépôt raspberrypi/firmware)
        └─> config.txt  (choix kernel / dtb / overlays)
             └─> kernel*.img + .dtb + overlays
                  └─> cmdline.txt  (root=PARTUUID=…)
                       └─> systemd  → nova-desktop.target
```

## Ce que NOVA ne fait pas

- Recompiler le firmware VideoCore (non open source).
- Générer un `bootcode.bin` (obsolète depuis le Pi 4, en EEPROM).
- Utiliser GRUB sur Raspberry Pi (le Pi ne démarre pas via GRUB).
