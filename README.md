# IMPETUS

Progetto di tesi triennale in Ingegneria Informatica e dell'Automazione (Politecnico di Bari).

Applicazione mobile in Flutter dedicata alla Computer Vision per l'analisi biomeccanica in tempo reale dei movimenti tramite fotocamera dello smartphone, progettata su un'architettura modulare multi-disciplina con la **kickboxing** come caso di studio principale e un modulo dimostrativo dedicato al **fitness (`SquatAnalyzer`)**.

## Architettura a livelli

1. **Acquisizione e astrazione scheletrica (`lib/core/biomechanics/movement_analyzer.dart`)**:
   - Acquisizione frame da fotocamera on-device e stima dei landmark con Google ML Kit Pose Detection (BlazePose).
   - Astrazione `MovementPose` / `NormalizedPoint3D` e interfaccia generica `MovementAnalyzer<TEvent>` per disaccoppiare il backend di visione dai motori di analisi specifici per disciplina.
2. **Condizionamento del segnale e geometria (`lib/core/math/one_euro_filter.dart`, `lib/core/math/geometry_utils.dart`, `lib/features/training/engine/pose_smoother.dart`)**:
   - Filtraggio adattivo *One Euro Filter* (`OneEuroFilter` / `PoseSmoother`) sui singoli landmark (con attenuazione dedicata per la coordinata di profondità `z` e gestione delle brevi occlusioni).
   - Calcolo degli angoli articolari 2D/3D tramite `GeometryUtils`.
3. **Analisi di dominio e FSM**:
   - **Kickboxing (`lib/features/training/engine/biomechanics_engine.dart`, `limb_fsm.dart`)**: `BiomechanicsEngine` e macchine a stati finiti (`ArmFSM` / `LegFSM`) per calcolo velocità lineare planare 2D (scelta sui piani XY per evitare l'amplificazione del rumore monoculare su `z`), stima dell'energia cinetica traslazionale di impatto (`impactEnergyJ`), rotazione anca/spalla (torque), guardia e stabilità.
   - **Fitness Demo (`lib/features/fitness_demo/squat_analyzer.dart`)**: prototipo dimostrativo standalone (non esposto nella UI mobile e verificato nei test unitari) che implementa `MovementAnalyzer<SquatRepEvent>` a scopo di prova dell'estensibilità verso il dominio fitness.
4. **Persistenza, storico e sincronizzazione (`lib/main.dart`, `lib/core/services/sync_service.dart`)**:
   - Archiviazione locale cifrata con Hive (`FlutterSecureStorage`), consultazione storico sessioni (`workout_history`) e sincronizzazione cloud opzionale su Firebase Auth / Cloud Firestore (`SyncService`).
5. **Suite di test (`test/`)**:
   - Test unitari e widget per `OneEuroFilter`, `PoseSmoother`, `GeometryUtils` (2D/3D), `ArmFSM`/`LegFSM`, `BiomechanicsEngine` (tutti i colpi e i flag di errore), `SquatAnalyzer`, `TrainingController`, conversione NV21, `PosePainter` (`pose_painter_test.dart`) e `SessionReportPage`.

## Configurazione ambiente e Firebase

1. Copia `.env.dart.json.example` in `.env.dart.json` e inserisci i parametri Firebase (`FIREBASE_*`) se desideri abilitare autenticazione e sincronizzazione cloud (in assenza di configurazione l'app opera in modalità locale):
   ```bash
   cp .env.dart.json.example .env.dart.json
   ```
2. *(Opzionale per Android/CLI con Firebase)* `firebase.json` e `android/app/google-services.json` sono esclusi dal versionamento in `.gitignore`: utilizza `firebase.json.example` e `android/app/google-services.json.example` come riferimento se vuoi collegare un tuo progetto Firebase. Senza questi file l'app compila comunque in modalità locale.

## Comandi principali

```bash
flutter pub get
flutter analyze
flutter test
flutter run --dart-define-from-file=.env.dart.json
```

## Riferimenti tecnici

- **One Euro Filter:** Casiez, G., Roussel, N., & Vogel, D. (2012). *1 Euro Filter: A Simple Speed-Based Low-Pass Filter for Noisy Input in Interactive Systems*. ACM CHI '12.
- **Pose estimation on-device:** Bazarevsky, V. et al. (2020). *BlazePose: On-device Real-time Body Pose tracking*. CVPR Workshop (MediaPipe / Google ML Kit).
- **Modello antropometrico e cinematica colpi:** Winter, D. A. (2009). *Biomechanics and Motor Control of Human Movement* (tavole Dempster); Lenetsky, S., Harris, N., & Brughelli, M. (2013), *Strength & Conditioning Journal*, 35(2).
