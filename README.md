# Inférence MNIST avec AIfES : du STM32 au FPGA (ZedBoard) et première IP d'accélération
 
> Projet : déploiement d'un réseau de neurones MLP (reconnaissance de chiffres MNIST) avec la bibliothèque AIfES, d'abord sur microcontrôleur STM32, puis sur le SoC Zynq-7000 d'une ZedBoard. Une première IP matérielle (multiplieur flottant) a été conçue et intégrée dans AIfES, ce qui a permis d'analyser les limites de cette approche et de définir les améliorations à apporter. Cette dernière partie n'a pas été terminée (voir §9).

---
 
## 1. Contexte et objectifs
 
- Faire tourner une inférence MNIST (784 pixels vers 10 classes) avec AIfES sur STM32 puis sur un SoC FPGA |
- Comparer les sorties de la carte avec les valeurs attendues et mesurer la précision sur plusieurs images via un script Python |
- Identifier les goulots d'étranglement du code AIfES par l'analyse du code et la mesure |
- Concevoir une IP dans la partie PL (logique programmable) du Zynq, l'intégrer à AIfES et mesurer son effet |
- Comparer STM32 + CubeAI, STM32 + AIfES, FPGA + AIfES, FPGA + IP + AIfES (§13) |
 
---
## 2. Etapes
 
```mermaid
flowchart LR
    A["1. Notebook Jupyter<br/>MLP MNIST<br/>(référence logicielle)"] --> B["2. STM32 + AIfES<br/>test sur un échantillon"]
    B --> C["3. AIfES-Converter<br/>modèle vers code C"]
    C --> D["4. ZedBoard + AIfES<br/>UART + script Python"]
    D --> E["5. Analyse d'AIfES<br/>et mesure du temps"]
    E --> F["6. IP multiplieur<br/>AXI-Lite"]
    F --> G["7. Améliorations<br/>(non terminé)"]
    F --> H["8. Comparatif<br/>des plateformes"]
 
    style A fill:#e3f2fd,stroke:#1565c0
    style B fill:#e3f2fd,stroke:#1565c0
    style C fill:#e3f2fd,stroke:#1565c0
    style D fill:#e8f5e9,stroke:#2e7d32
    style E fill:#e8f5e9,stroke:#2e7d32
    style F fill:#fff3e0,stroke:#ef6c00
    style G stroke-dasharray: 5 5,fill:#fafafa,stroke:#9e9e9e
    style H fill:#f3e5f5,stroke:#6a1b9a
```
 
Bleu : chaîne logicielle de départ. Vert : portage sur FPGA et mesure. Orange : accélération matérielle. Gris pointillé : partie non terminée. Violet : synthèse.

## 3. Matériel et outils
 
### Matériel
 
| Élément | Détail |
|---|---|
| Carte FPGA | **ZedBoard** (SoC Zynq-7000, XC7Z020) |
| Processeur | ARM Cortex-A9 à 667 MHz (PS) |
| Horloge PL | `FCLK_CLK0` = 100 MHz |
| Liaison série | **UART1** du PS, MIO 48/49, 115200 bauds |
| Carte de comparaison | STM32L4R9 Discovery kit |
 
### Logiciel
 
| Outil | Rôle |
|---|---|
| Jupyter Notebook / Python | Entraînement, inférence de référence, statistiques |
| **AIfES** (Fraunhofer IMS) | Bibliothèque C d'IA embarquée |
| **AIfES-Converter** | Conversion d'un modèle Keras en code C AIfES |
| **X-CUBE-AI** (STMicroelectronics) | Référence de comparaison sur STM32 |
| **Vivado 2025.2** | Conception matérielle : Zynq PS, IP personnalisée, block design |
| **Vitis 2025.2** | Logiciel bare-metal (flot SDT, CMake/Ninja) |
| Python, `numpy`, `pyserial` | Script de test via UART |
 
---
 
## 4. Le modèle : MLP pour MNIST
 
```mermaid
flowchart LR
    I["Entrée<br/>784<br/>(image 28x28)"] --> D1["Dense 512"] --> R1["ReLU"]
    R1 --> D2["Dense 64"] --> R2["ReLU"]
    R2 --> D3["Dense 32"] --> R3["ReLU"]
    R3 --> D4["Dense 10"] --> S["Softmax"]
    S --> O["Sortie<br/>10 probabilités"]
 
    style I fill:#e3f2fd,stroke:#1565c0
    style O fill:#e8f5e9,stroke:#2e7d32
```
 
| Couche | Poids | Biais | Total |
|---|---:|---:|---:|
| Dense 784 → 512 | 401 408 | 512 | 401 920 |
| Dense 512 → 64 | 32 768 | 64 | 32 832 |
| Dense 64 → 32 | 2 048 | 32 | 2 080 |
| Dense 32 → 10 | 320 | 10 | 330 |
| **Total** | | | **437 162** |

- **Prétraitement** : pixels normalisés dans **[-0,5 ; +0,5]** (par exemple `x/255 - 0.5`). Les mêmes valeurs doivent être envoyées à la carte.

## 5. Fonctionnement d'AIfES-Converter
 
- Notebook Jupyter : Il charge MNIST, entraîne le MLP, mesure la précision et exporte des données de test (`MNIST_xtest_NN_C2_16_10.npy`, `MNIST_ytest_NN_C2_16_10.npy`). Il sert de **référence logicielle** : la carte doit produire des sorties cohérentes avec lui.
- AIfES-Converter : Il transforme le modèle entraîné en code C.
 
```mermaid
flowchart LR
    K["Modèle entraîné<br/>(Keras)"] --> C["AIfES-Converter"]
    C --> H["aifes_f32_fnn.h<br/>couches AILAYER_DENSE_F32_A(...)"]
    C --> W["Poids et biais<br/>(tableaux float32)"]
    H --> F["aifes_f32_fnn_create_model()<br/>aifes_f32_fnn_inference()"]
    W --> F
 
    style C fill:#fff3e0,stroke:#ef6c00
```
 
---
 
## 6. AIfES sur ZedBoard
 
### 6.1 Architecture du système
 
```mermaid
flowchart LR
    subgraph PC["PC (Windows)"]
        PY["Script Python<br/>numpy + pyserial<br/>X_test / Y_test (.npy)"]
    end
 
    subgraph ZED["ZedBoard - Zynq-7000"]
        subgraph PS["PS : Processing System"]
            ARM["ARM Cortex-A9<br/>programme bare-metal<br/>AIfES float32"]
            UART["UART1<br/>0xE0001000<br/>MIO 48/49"]
            DDR[("DDR3<br/>poids + activations<br/>~1,75 Mo")]
        end
        subgraph PL["PL : logique programmable"]
            IP["IP multiplieur<br/>float32 (§8)"]
        end
    end
 
    PY <-->|"USB (CP2102)<br/>115200 bauds 8N1"| UART
    UART <--> ARM
    ARM <--> DDR
    ARM <-->|"AXI-Lite (registres)"| IP
 
    style IP fill:#fff3e0,stroke:#ef6c00
```
  
### 6.2 Organisation du code
 
| Fichier | Rôle |
|---|---|
| `main.c` | Initialisation UART, création du modèle, boucle réception → inférence → émission, chronométrage |
| `aifes_config.c/.h` | Configuration d'AIfES et redirection de l'affichage vers l'UART |
| `aifes/` | Bibliothèque AIfES (dont `aimath_f32_default.c`, voir §7) |
| `ip_user/mult_float32.c/.h` | Pilote applicatif de l'IP multiplieur (§8) |
| `UserConfig.cmake` | Sources, définition `USE_MULT_IP`, bibliothèques |
| `python/main.py` | Script de test et de statistiques via UART |
 
Fonctions de `main.c` :
 
| Fonction | Rôle |
|---|---|
| `uart_init()` | Configuration de l'UART (lookup, init, 115200 bauds) |
| `uart_sync()` | Attend `0xAB`, répond `0xCD`, vide le FIFO de réception |
| `uart_recv_frame()` | Reçoit une trame avec délai maximal entre octets (500 ms) ; retourne une erreur si elle est interrompue |
| `uart_send()` | Émission octet par octet (bloquante) |
| `main()` | Création du modèle, synchronisation, boucle d'inférence avec mesure du temps |
 
### 6.3 Protocole de communication
 
Paramètres : **115200 bauds, 8N1**, sans contrôle de flux.
 
```mermaid
sequenceDiagram
    participant PC as PC (Python)
    participant Z as ZedBoard (Cortex-A9)
 
    Note over Z: create_model() puis uart_sync()
    loop jusqu'à réponse
        PC->>Z: 0xAB
    end
    Z->>PC: 0xCD
    Note over PC,Z: Synchronisés (tampons vidés)
 
    loop pour chaque image
        PC->>Z: 784 x float32 (3136 octets, little-endian)
        Note over Z: XTime_GetTime(t0)<br/>aifes_f32_fnn_inference()<br/>XTime_GetTime(t1)
        Z->>PC: 10 x float32 (40 octets)
        Z->>PC: temps d'inférence en µs (uint32, 4 octets)
        Note over PC: argmax(sortie) comparé à argmax(attendu)
    end
```
 
| Direction | Contenu | Taille |
|---|---|---:|
| PC → carte | Image normalisée, 784 `float32` little-endian | 3 136 octets |
| Carte → PC | Sortie du réseau (10 `float32`) puis temps d'inférence (`uint32`, µs) | 44 octets |
 
**Resynchronisation automatique.** Si le PC redémarre ou si une trame est interrompue, la carte attendrait des octets qui ne viendront jamais. Si plus de 500 ms s'écoulent entre deux octets d'une trame, la carte l'abandonne et retourne à `uart_sync()` : plus besoin de relancer le programme à chaque exécution du script.
 
**Côté PC.** `reset_input_buffer()` avant chaque envoi élimine toute réponse en retard (cause d'un décalage de flux observé : précision catastrophique malgré des entrées correctes). Le délai de lecture est de 1 s pendant la synchronisation et plus long pendant l'inférence.
 
### 6.4 Mesure du temps d'inférence
 
Le temps est mesuré **sur la carte**, autour de l'appel `aifes_f32_fnn_inference()`, avec le timer global du Cortex-A9 (`XTime_GetTime`, 333,33 MHz = CPU / 2), puis renvoyé au PC en µs. Il **exclut le transfert UART** (environ 0,3 s par image à 115200 bauds, qui masquerait le temps de calcul).
 
### 6.5 Script Python et statistiques
 
`evaluate_model_on_STM32` retourne :
 
| Variable | Contenu |
|---|---|
| `accuracy` | taux de bonnes prédictions (0 à 1) |
| `expected` / `predicted` | chiffres attendus / prédits |
| `confusion` | matrice 10×10 (lignes = attendu, colonnes = prédit) |
| `times_us` | temps d'inférence mesurés sur la carte, par image |
 
---
 
## 7. Analyse d'AIfES et choix de l'accélération
 
```mermaid
flowchart TB
    APP["Application<br/>main.c"] --> EXP["aifes_f32_fnn_inference()<br/>(code généré)"]
    EXP --> ALG["aialgo_sequential_inference<br/>(parcours des couches)"]
    ALG --> LAY["ailayer_dense / relu / softmax"]
    LAY --> MATH["aimath_f32_default.c"]
    MATH --> HOT["aimath_f32_default_linear<br/>y = x.W + b<br/>3 boucles imbriquées"]
 
    style HOT fill:#fff3e0,stroke:#ef6c00
    style MATH fill:#e3f2fd,stroke:#1565c0
```
 
- **Point chaud** : `aimath_f32_default_linear`, appelée par chaque couche dense. Sa boucle interne exécute `sum += a[i*n + k] * b[k*m + j]`.
- **Ordre de lecture des poids** : AIfES stocke `W[k*n_out + j]`. La version logicielle a `j` en boucle externe, donc lit `W` avec un pas de `n_out` éléments.
 
Un accélérateur est utile seulement si ses données arrivent **sans passer par le CPU**. Le coût d'un accès AXI-Lite est très supérieur à celui d'une multiplication sur le Cortex-A9 : une IP pilotée « une opération par accès » ne peut donc pas battre le CPU. L'IP du §8 teste cette hypothèse, et le §9 décrit l'architecture qui permettrait de la dépasser.
 
---
 
## 8. IP : multiplieur float32 en AXI-Lite
 
### 8.1 Architecture
 
Cœur flottant Xilinx (Floating-point Operator, Multiply, Single, NonBlocking) derrière un esclave AXI-Lite généré par l'assistant de Vivado (4 registres).
 
```mermaid
flowchart LR
    CPU["Cortex-A9"] -->|"AXI-Lite : A, B"| REG["Registres<br/>slv_reg0 (A)<br/>slv_reg1 (B)"]
    REG --> FP["Cœur flottant<br/>Multiply float32"]
    FP --> RES["result_reg"]
    RES -->|"AXI-Lite : lecture"| CPU
 
    style FP fill:#fff3e0,stroke:#ef6c00
```
 
| Offset | Registre | Accès | Contenu |
|---|---|---|---|
| 0x00 | A | écriture | opérande A (bits d'un float32) |
| 0x04 | B | écriture | opérande B |
| 0x08 | résultat | lecture | A × B |
| 0x0C | non utilisé | | |
 
Vivado impose une puissance de 2 pour le nombre de registres (le décodage d'adresse utilise un nombre entier de bits), avec un minimum de 4.
 
Les registres contiennent les bits IEEE-754 du `float`. Un simple cast `(u32)3.0f` donnerait 3 et non `0x40400000` : la conversion se fait par copie mémoire (`memcpy`), dans le pilote applicatif.
  
### 8.3 Intégration dans AIfES
 
Le pilote applicatif (`mult_float32.c/.h`) encapsule l'écriture des opérandes, l'attente de la latence du cœur flottant, la lecture du résultat et les conversions float/bits. Dans `aimath_f32_default_linear`, la multiplication de la boucle interne est remplacée sous `#ifdef USE_MULT_IP` :
 
```c
#ifdef USE_MULT_IP
    sum += MULT_FLOAT32_Multiply(XPAR_MULT_FLOAT32_0_BASEADDR, a_data[...], b_data[...]);
#else
    sum += a_data[...] * b_data[...];
#endif
```
 
L'addition et le biais restent sur le CPU, dans le même ordre : le résultat doit être identique bit à bit à la version logicielle.
 
### 8.4 Résultats et analyse
 
```mermaid
sequenceDiagram
    participant CPU as Cortex-A9
    participant IP as IP multiplieur
 
    Note over CPU,IP: pour CHAQUE multiplication (x 437 000 par image)
    CPU->>IP: écriture AXI-Lite : A  (≈ 100 à 300 ns)
    CPU->>IP: écriture AXI-Lite : B
    Note over IP: latence du coeur flottant (~10 cycles)
    CPU->>IP: lecture AXI-Lite : résultat
    IP-->>CPU: A x B
    Note over CPU: la multiplication elle-même coûte quelques ns
```
 
Aucune accélération n'a été obtenue. Le multiplieur n'est pas en cause : c'est le **transport des données** entre le CPU et lui. Chaque multiplication demande trois accès AXI-Lite (deux écritures, une lecture), dont le coût dépasse celui du calcul sur le Cortex-A9. Environ 437 000 multiplications par image rendent même l'inférence plus lente qu'en logiciel seul.
 
Cette IP a toutefois permis de valider toute la chaîne : création d'une IP dans Vivado, export du XSA, accès aux registres depuis Vitis, intégration dans le code d'AIfES et mesure du temps.

 
---
 
## 9. Pistes d'amélioration (partie non terminée)
  
### 9.1 Ce qu'il faut améliorer
 
Le problème de l'IP du §8 n'est pas le calcul mais le **transfert des données** : le CPU fournit chaque opérande par un accès AXI-Lite. L'amélioration consiste à faire **venir les poids directement depuis la mémoire**, sans passer par le CPU, et à faire **accumuler le résultat dans l'IP**.
 
```mermaid
flowchart TB
    subgraph ACT["Architecture actuelle (§8)"]
        direction LR
        C1["Cortex-A9"] -->|"2 écritures + 1 lecture<br/>AXI-Lite par MAC"| M1["IP multiplieur"]
    end
 
    subgraph CIB["Architecture visée (non réalisée)"]
        direction LR
        D2[("DDR3<br/>poids W")] ==>|"AXI DMA<br/>flux de poids"| M2["IP couche dense<br/>MAC float32 en pipeline<br/>mémoires locales x et y"]
        C2["Cortex-A9"] -->|"AXI-Lite : commande,<br/>x en entrée, y en sortie<br/>(quelques centaines d'accès)"| M2
    end
 
    style M1 fill:#fff3e0,stroke:#ef6c00
    style M2 stroke-dasharray: 5 5,fill:#fafafa,stroke:#9e9e9e
```
 
### 9.2 Éléments à ajouter à l'IP
 
| Élément | Rôle |
|---|---|
| Additionneur flottant et mémoire d'accumulateurs `y` | accumuler les produits dans l'IP au lieu de les renvoyer au CPU |
| Mémoire locale pour `x` | le CPU y écrit l'entrée une seule fois (au plus 784 valeurs) |
| Entrée **AXI-Stream** pour les poids | recevoir `W` à raison d'un poids par cycle |
| **AXI DMA** (voie lecture mémoire → flux seulement) | lire les poids en DDR sans le CPU |
| FSM | séquencer les lignes et gérer le départ et la fin de calcul |
| Branchement dans AIfES | appeler l'IP dans `aimath_f32_default_linear` à la place des trois boucles |
 
L'implémentation matérielle de cette IP devrait nettement améliorer le temps d'éxecution de l'inférence.
 
---
 
## 10. Problèmes rencontrés et solutions
 
| # | Symptôme | Cause | Solution |
|---|---|---|---|
| 1 | précision catastrophique avec Python, très bonne avec une valeur codée en dur | réponse en retard restée dans le tampon de réception : flux décalé | `reset_input_buffer()` avant chaque envoi ; validation par test de bouclage (20/20 trames identiques) |
| 2 | impossible de relancer le script Python sans relancer la carte | la carte lit le `0xAB` de synchronisation comme un pixel de l'image suivante | resynchronisation : abandon de la trame après 500 ms sans octet |
| 3 | l'IP ne procure aucun gain de temps | accès AXI-Lite : coût par opération supérieur au calcul sur CPU | analyse du §8.4 et architecture proposée au §9 |
 
---
 
## 12. Structure du dépôt et reproduction
 
```
Embedded_AI_MNIST/
├── README.md
├── Code_python/                           # côté PC
│   ├── emnist_code_v2.ipynb               # notebook MNIST (référence logicielle)
│   ├── test_mnist_on_fpga.py              # test via UART sur la ZedBoard
│   ├── test_mnist_on_stm32.py             # test via UART sur le STM32
│   ├── data/                              # MNIST_xtest_NN_C2_16_10.npy, MNIST_ytest_NN_C2_16_10.npy
│   └── f32/                               # sortie d'AIfES-Converter avec aifes_f32_fnn.h, aifes_f32_weights.h
├── STM32/                                 # projet STM32CubeIDE (STM32L4R9AIIX) avec CubeAI
└── AifES/
    ├── Projet_aifes_stm32/                # projet STM32CubeIDE (STM32L4R9AIIX) avec AIfES
    │   └── Core/ (aifes/, Src/main.c)
    ├── ip_repo/
    │   └── mult_float32_1_0/              # IP multiplieur float32 (§8)
    └── aifes_vivado/
        ├── aifes_vivado.xpr               # projet Vivado (block design Core_aifes)
        ├── Core_aifes_wrapper.xsa / .bit  # matériel exporté (XSA) et bitstream
        ├── platform_aifes/                # plateforme Vitis (export, zynq_fsbl)
        ├── drivers/mult_float32_v1_0/     # pilote de l'IP
        └── app_aifes_arm/                 # application bare-metal Cortex-A9
            ├── src/                       # main.c
            ├── ip_user/                   # mult_float32.c/.h 
            └── aifes/                     # bibliothèque AIfES
```
**Reproduire côté carte.**
1. Vivado : ouvrir `AifES/aifes_vivado/aifes_vivado.xpr` (dépôt d'IP : `AifES/ip_repo`), générer le bitstream, exporter le XSA avec le bitstream.
2. Vitis : mettre à jour `platform_aifes` avec le XSA, vérifier le nom `XPAR_MULT_FLOAT32_0_BASEADDR` dans `xparameters.h`, construire `app_aifes_arm`.
3. Configuration de lancement : *Program FPGA*, `ps7_init`, `ps7_post_config`.
4. Lancer, puis exécuter `python test_mnist_on_fpga.py` depuis `Code_python/`.
 
**Reproduire côté STM32.** Ouvrir `STM32/Projet_stm32_mnist` (CubeAI) ou `AifES/Projet_aifes_stm32` (AIfES) dans STM32CubeIDE, flasher, puis lancer `python test_mnist_on_stm32.py`. Attention, il se peut qu'il y ait des fois warning, dans ce cas il suffit de relancer le run un seconde fois et le situation sera reglée.
 
**Dépendances PC.**
```bash
pip install pyserial numpy
python test_mnist_on_fpga.py   # N images : valeur réglée dans __main__
```
 
---
 
## 13. Comparatif des performances
 
### 13.1 Conditions de mesure 
 
| Plateforme | Compteur |
|---|---|
| STM32 | compteur de cycles DWT (`DWT->CYCCNT`) ou timer matériel, converti en µs avec la fréquence du cœur |
| ZedBoard (Cortex-A9) | timer global, `XTime_GetTime` (333,33 MHz) |
| ZedBoard + IP | même timer, autour de l'appel d'inférence complet |
 
### 13.2 Tableau de performance

 | Configuration | Temps d'inférence | Accuracy (100 images) | Remarque |
|---|---:|---:|---|
| STM32 + CubeAI | 35 706 µs | 0,90 | Référence industrielle, optimisée pour le Cortex-M4 (120 MHz). |
| STM32 + AIfES | 292 294 µs | 0,89 | Environ 8,2 fois plus lent que CubeAI sur la même carte. |
| FPGA (Cortex-A9) + AIfES | 14 376 µs | 0,89 | Logiciel seul, sans IP. Environ 20 fois plus rapide qu'AIfES sur STM32 et 2,5 fois plus rapide que CubeAI. |
| FPGA + IP multiplieur + AIfES | Non mésuré | Non mésuré |  |

### Lecture des résultats

- **Même bibliothèque, deux plateformes :** AIfES s'exécute en 14,4 ms sur le Cortex-A9 contre 292,3 ms sur le Cortex-M4, soit environ 20 fois plus vite. Le rapport des fréquences n'est que de 5,6 : le reste vient de l'architecture (caches, pipeline, unité flottante) et de la mémoire.
- **Même plateforme, deux bibliothèques :** sur le STM32, X-CUBE-AI (35,7 ms) est environ 8,2 fois plus rapide qu'AIfES (292,3 ms). CubeAI est optimisé pour le Cortex-M4, alors qu'AIfES utilise ici ses implémentations C génériques.
- **Ordre de grandeur :** la ZedBoard avec AIfES est environ 2,5 fois plus rapide que le STM32 avec CubeAI.
- **Précision :** les trois configurations mesurées donnent 0,89 à 0,90, soit un écart d'une image sur 100. Côté STM32, les sorties sont converties en `uint8` avant l'envoi, ce qui peut départager différemment deux sorties très proches.

  
---
 
## 14. Références
 
- AIfES (Fraunhofer IMS) : <https://github.com/Fraunhofer-IMS/AIfES_for_Arduino>
- AIfES-Converter et exemples de déploiement (voir code python)
- X-CUBE-AI (STMicroelectronics) : documentation officielle
- ZedBoard Hardware User's Guide (Digilent / Avnet)
- Base de données MNIST : <http://yann.lecun.com/exdb/mnist/>
