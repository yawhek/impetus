# IMPETUS

Framework mobile modulare per l'analisi cinematica del movimento umano tramite computer vision on-device (kickboxing e demo offline `SquatAnalyzer`).

## Pipeline attiva
- Acquisizione frame e astrazione `MovementPose` su Google ML Kit Pose Detection (BlazePose).
- Filtraggio adattivo One Euro (`OneEuroFilter`) e funzioni geometriche 2D/3D (`GeometryUtils`).
- Primo analizzatore dimostrativo offline `SquatAnalyzer` su contratto `MovementAnalyzer`.

## Configurazione e comandi
- Avvio locale (senza configurazione cloud obbligatoria): `flutter pub get && flutter run`
- Firebase opzionale: copiare `.env.dart.json.example` in `.env.dart.json` e avviare con `--dart-define-from-file=.env.dart.json` (`firebase.json` escluso dal versioning)
- Verifica statica e suite unit test: `flutter analyze` e `flutter test`

## Riferimenti tecnici
- Casiez, G., Roussel, N., & Vogel, D. (2012). *1 Euro Filter: A Simple Speed-Based Low-Pass Filter for Noisy Input in Interactive Systems*. ACM CHI '12.
- Bazarevsky, V. et al. (2020). *BlazePose: On-device Real-time Body Pose tracking*. CVPR Workshop (MediaPipe / Google ML Kit).
