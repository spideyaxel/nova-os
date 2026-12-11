# 04 — Journal d'avancement (état réel)

> Ce fichier est la source de vérité sur ce qui a été **fait**, **vérifié** et
> **pas encore fait**. Il est mis à jour à chaque phase. Aucune case n'est
> cochée sans preuve d'exécution.

Dernière mise à jour : 2026-12-11

---

## Phase 0 — Infrastructure : FAITE (partiellement vérifiée)

| Livrable | État | Preuve |
|---|---|---|
| Analyse du poste | ✅ réelle | commandes exécutées, `documentation/00-host-analysis.md` |
| Architecture de build | ✅ écrite | `documentation/01-build-architecture.md` |
| Design system (4 références) | ✅ écrit | `documentation/02-design-system.md` |
| Jetons de design | ✅ **vérifiés** | `node tests/check-tokens.mjs` → 12 ratios conformes |
| Arborescence du dépôt | ✅ créée | 19 dossiers de premier niveau |
| Manifeste LFS (90 paquets + 9 patches) | ✅ réel | extrait de `linuxfromscratch.org`, MD5 inclus |
| Pins noyau/firmware | ✅ réels | `raspberrypi/linux@7e257d1`, `firmware@73879f6` (2026-12-10) |
| Scripts de pipeline (00→90) | ✅ écrits | non exécutés — pas d'hôte Linux |
| CI GitHub Actions ARM64 | ✅ écrite | `ci.yml` + `build-arm64.yml`, non déclenchée |
| Nettoyage disque runner (14→40 Gio) | ✅ écrit | `scripts/ci/free-disk-space.sh` |
| Recettes chapitre 6 | ✅ 17/17 écrites | commandes extraites du livre |
| Recettes chapitre 8 | ⬜ 0/79 | ordre défini dans `packages/ch08/ORDER.tsv` |

---

## Ce qui a été vérifié par exécution

1. **Poste de développement** — architecture, RAM, disque, outils : mesurés.
   Conclusion : `AMD64`, sans WSL/GCC → **incapable de compiler NOVA OS**.
2. **Connectivité des sources** — 5 sources officielles répondent `200`.
3. **Manifeste** — 90 paquets, 9 patches, 5 sans MD5 upstream (épinglés TOFU).
4. **Jetons de design** — contraste WCAG calculé, 12/12 conformes, thème clair
   et sombre.
5. **Versions du livre** — `gcc-16.2.0`, `binutils-2.47`, `glibc-2.44`,
   `systemd-261.2`, `linux-7.1.8`, publié le 2026-09-01.

## Ce qui n'a PAS été exécuté

- Aucun script shell n'a été lancé : ils exigent `bash`, `make`, `gcc`, root
  et un noyau Linux. Le poste est Windows et non élevé.
- Aucune source n'a été téléchargée (le manifeste est prêt, pas le cache).
- Aucune ligne de code NOVA Desktop n'existe encore.
- Aucune image n'a été produite, donc **aucun démarrage n'a été observé**.

---

## Prochaines étapes, dans l'ordre

| # | Action | Bloquant ? |
|---|---|---|
| 1 | ~~Choisir l'hôte de build~~ → **GitHub Actions ARM64** | ✅ décidé |
| 2 | Pousser le dépôt sur GitHub (public) et lancer `build-arm64` stage `prepare` | non |
| 3 | Valider `make sources` (90 + 2 tarballs) sur runner réel | non |
| 4 | Valider `make toolchain` puis `make temp-tools` | non |
| 5 | Écrire les 79 recettes chapitre 8 | oui pour `make system` |
| 6 | Lancer stage `full` → obtenir `NOVA-OS.img.xz` | — |
| 7 | Flasher et **observer le `login:` sur Pi réel** | — |
| 8 | Phase 6 : Mesa + Qt + labwc | après boot validé |

---

## Décisions techniques prises

| Décision | Raison |
|---|---|
| Rester fidèle au livre LFS plutôt que cross-compiler depuis x86 | chaque écart est un bug silencieux (TLS, crt1.o, détection de features) |
| `defconfig` Raspberry Pi + fragments, jamais un `.config` manuel | une defconfig manuelle de SoC casse des centaines d'options |
| Un `config.txt` par modèle, PARTUUID dans `cmdline.txt` | le nom du périphérique change (SD/USB/NVMe) |
| Inter/Inter Display/JetBrains Mono au lieu de SF Pro | SF Pro est propriétaire ; Inter est OFL |
| labwc plutôt qu'un compositeur maison | wlroots fournit DRM/KMS/session ; stabilité prioritaire |
| Scripts qui échouent fort, avec tampons d'idempotence | reprise après 6 h de build sans tout refaire |

---

## Risques identifiés

| Risque | Impact | Mitigation |
|---|---|---|
| Build ch. 8 = 79 recettes à écrire | plusieurs jours de travail | ordre + format déjà figés, runner opérationnel |
| `sed '6031s/$add_dir//'` dépend du numéro de ligne | cassant si la version change | épinglé sur binutils-2.47 exactement |
| Pi 5 : `vc4-kms-v3d` encore évolutif | pas de Wayland accéléré | marqué « à valider » dans `config.txt.rpi5` |
| OneDrive comme racine de build | corruption / lenteur | `nova_guard_workspace` avertit, `NOVA_BUILD_ROOT` dédié |
| 96 Go libres seulement | build desktop Qt impossible | workspace sur disque séparé recommandé |
