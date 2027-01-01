# Twinphone on the Microsoft Store

Everything to paste into Partner Center. Images are made by the build in `data\store\listing\`.

## Before you submit: the Android licence

Twinphone downloads Android and its emulator from Google, after the user reads and accepts the Android SDK License. Section 3.1 of that license says the SDK is for developing applications. Using it as a personal second phone is not clearly covered, so Google or Microsoft could object. This is not legal advice. Nothing from Google is inside the package.

## 1. Product identity

1. Partner Center, Apps and games, New product, MSIX or PWA app. Reserve the name **Twinphone**.
2. Open Product management, Product identity. Copy the three values into `app\store\identity.json`:

| Partner Center | identity.json |
|---|---|
| Package/Identity/Name | `name` |
| Package/Identity/Publisher | `publisher` |
| Package/Properties/PublisherDisplayName | `publisherDisplayName` |

3. Build again:

```
powershell -ExecutionPolicy Bypass -File app\store\build-store.ps1
```

4. Start the submission and upload `data\store\Twinphone-<version>.msix` in Packages. Leave it unsigned: the Store signs it.

## 2. Pricing and availability

- Price: Free
- Markets: all
- Visibility: Private audience for the first version, to test the real install. Then Public.

## 3. Properties

- Category: Utilities & tools. Subcategory: none
- Privacy policy: https://novafox.fr/privacy/
- Website: https://novafox.fr/apps/twinphone/
- Support contact: https://novafox.fr/contact/
- System requirements: Windows 10 version 2004 or later, 64 bit Intel or AMD processor with virtualization, 8 GB of memory (16 GB recommended), 10 GB of free space
- Product declarations: none of the boxes apply

## 4. Age ratings

Answer the questionnaire like this. Read the rating it gives before you accept it.

- Category: Utility, productivity, communication or other
- Does the app let users interact or exchange content: No
- Does the app share the user's location: No
- Does the app allow digital purchases: No
- Is the app a web browser or search engine: No
- Does the app show unrestricted internet content: Yes (the virtual phone is a full Android with its own browser)

## 5. Store listing, English (United States)

**Description**

Twinphone needs the Android™ emulator made by Google. The app downloads it for you (about 2.4 GB) after you accept Google's license. It also needs a PC with virtualization turned on, and the free Twinphone app on your Android phone.

Carry a second phone without carrying a second phone. Twinphone runs a virtual Android phone on your PC and opens it full screen on the phone in your hand, with touch, sound and rotation.

Setup takes three steps. Choose an Android version and Twinphone downloads it, with the size, the progress and the time left. Scan a code to get the phone app. Type a pairing code, and your second phone is there.

Keep separate apps and accounts on it, with or without the Play Store. Create several phones and choose their power and storage. Your phone and your PC talk directly over your own network.

Free, no ads, no Twinphone account.

Android is a trademark of Google LLC. Twinphone is not made or endorsed by Google.

**What's new in this version**

First Microsoft Store version. A guided setup in three steps, downloads you can cancel and resume, a code to get the phone app, and new settings for the port, the phones folder and pairing.

**Product features**

- A virtual Android phone on your PC, full screen on your real phone
- Guided setup with download size, progress and time left
- Downloads that resume where they stopped
- Scan a code to get the phone app
- Android 14, 15 or 16, with or without the Play Store
- Several phones, each with its own power and storage
- Touch, sound, rotation, shared clipboard and your own keyboard
- Choose the port, the folder for your phones and who can pair
- Starts with Windows if you want, waits quietly in the tray
- English and French, light, dark or system theme

**Screenshots**: `screenshot-1.png` to `screenshot-4.png` (1600 x 900)

**Store logo (1:1)**: `store-logo-300.png`

**Short description**: A second phone that runs on your PC and opens full screen on your own Android phone.

**Search terms**: second phone, virtual phone, phone on pc, dual phone, work phone, remote phone

**Copyright**: © 2027 NovaFox

**Additional license terms**: Includes the scrcpy server (Apache License 2.0). Source: https://github.com/Genymobile/scrcpy

## 6. Store listing, French (France)

**Description**

Twinphone a besoin de l'émulateur Android™ de Google. L'appli le télécharge pour toi (environ 2,4 Go) une fois que tu as accepté la licence de Google. Il faut aussi un PC avec la virtualisation activée, et l'appli gratuite Twinphone sur ton téléphone Android.

Un second téléphone, sans rien de plus dans la poche. Twinphone fait tourner un téléphone Android virtuel sur ton PC et l'ouvre en plein écran sur le téléphone que tu as en main, avec le toucher, le son et la rotation.

La mise en place se fait en trois étapes. Choisis une version d'Android et Twinphone la télécharge, avec la taille, la progression et le temps restant. Scanne un code pour installer l'appli du téléphone. Tape un code d'appairage, et ton second téléphone est là.

Gardes-y des applis et des comptes séparés, avec ou sans le Play Store. Crée plusieurs téléphones et choisis leur puissance et leur stockage. Ton téléphone et ton PC se parlent directement sur ton réseau.

Gratuit, sans publicité, sans compte Twinphone.

Android est une marque de Google LLC. Twinphone n'est ni créé ni approuvé par Google.

**Nouveautés de cette version**

Première version sur le Microsoft Store. Une mise en place guidée en trois étapes, des téléchargements que tu peux annuler et reprendre, un code pour installer l'appli du téléphone, et de nouveaux réglages pour le port, le dossier des téléphones et l'appairage.

**Fonctionnalités**

- Un téléphone Android virtuel sur ton PC, en plein écran sur ton vrai téléphone
- Mise en place guidée avec taille, progression et temps restant
- Téléchargements qui reprennent où ils s'étaient arrêtés
- Un code à scanner pour installer l'appli du téléphone
- Android 14, 15 ou 16, avec ou sans le Play Store
- Plusieurs téléphones, chacun avec sa puissance et son stockage
- Toucher, son, rotation, presse-papiers partagé et ton propre clavier
- Choisis le port, le dossier des téléphones et qui peut s'appairer
- Démarre avec Windows si tu veux, attend discrètement dans la zone de notification
- Anglais et français, thème clair, sombre ou système

**Captures d'écran** : `screenshot-fr-1.png` à `screenshot-fr-4.png`

**Description courte** : Un second téléphone qui tourne sur ton PC et s'ouvre en plein écran sur ton téléphone Android.

**Mots clés** : second téléphone, téléphone virtuel, téléphone sur pc, double téléphone, téléphone pro

## 7. Submission options, Notes for certification

Paste this in "Notes for certification":

Twinphone is a desktop (Win32) app packaged as MSIX. It runs a virtual Android phone on the PC with Google's official Android emulator and shows it on the user's own Android phone over the local network. The emulator and the Android system image are not in the package. They are downloaded from dl.google.com only after the user reads and accepts Google's Android SDK License on the "New virtual phone" page, and they are checked before use. The download is about 2.4 GB and can be cancelled. The emulator needs Windows Hypervisor Platform. If it is off, or if the PC has an ARM processor, the Home tab says so and explains what to do. A test machine that is itself a virtual machine usually cannot run it.

To test: start Twinphone. The Home tab shows three steps. 1, press Choose, turn on "I accept the Android SDK License" and press Create. 2, press Show the code and scan it with an Android 11 or later phone, or open https://novafox.fr/apps/twinphone/ on it, then install the phone app. 3, open the phone app on the same Wi-Fi, choose the PC and type the six digit code. Tap the virtual phone to open it full screen. Without a second device, steps 1 and the Settings and About tabs can be tested alone.

Twinphone never asks for elevation and does not use allowElevation. The windows.firewallRules extension lets phones on the local network reach Twinphone.exe: TCP 1025 to 64999 because the user can choose the port in Settings (27190 by default, only one is open at a time), and UDP 27191 to find the PC. The app refuses addresses outside private networks, and a phone must be paired with a code. Settings, Connection, Help shows a PowerShell command the user can copy if another firewall rule gets in the way; the app does not run it. Start with Windows uses the windows.startupTask extension and is off by default. The About page has a button that opens novafox.fr.

If the user moves the phones to another folder in Settings, the app tells them that Windows does not delete that folder at uninstall. By default everything is in the app's own data folder and is removed with it.

**Restricted capability justification (runFullTrust)**: Twinphone is a Win32 desktop app. It needs full trust to start and stop the Android emulator and adb as separate processes, to accept connections from the user's phone on the local network, and to stay in the notification area.

## 8. After the first private install, check

- The three steps, and a phone that opens on a real Android phone
- The phone finds the PC without the PowerShell command (firewall rules of the package)
- Start with Windows, the desktop shortcut and the phones folder
- Uninstall removes the virtual phones
