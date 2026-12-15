using System.Collections.Generic;

namespace Twinphone
{
    internal static class L
    {
        public static string Lang = "en";

        private static readonly Dictionary<string, string[]> texts = new Dictionary<string, string[]>
        {
            { "tabHome", new[] { "Home", "Accueil" } },
            { "tabSettings", new[] { "Settings", "Paramètres" } },
            { "tabAbout", new[] { "About", "À propos" } },
            { "stSetup", new[] { "Let's set up Twinphone", "Installons Twinphone" } },
            { "hintSetup", new[] { "Install the Android emulator below to create your virtual phone.", "Installez l'émulateur Android ci-dessous pour créer votre téléphone virtuel." } },
            { "stEmpty", new[] { "Create your virtual phone", "Créez votre téléphone virtuel" } },
            { "hintEmpty", new[] { "Choose New below and pick an Android version.", "Choisissez Nouveau ci-dessous et une version d'Android." } },
            { "stReady", new[] { "Waiting for your phone", "En attente de votre téléphone" } },
            { "hintReady", new[] { "Open Twinphone on your phone and choose {0}.", "Ouvrez Twinphone sur votre téléphone et choisissez {0}." } },
            { "stLive", new[] { "{0} is connected", "{0} est connecté" } },
            { "hintLive", new[] { "Showing {0} on the phone.", "Affiche {0} sur le téléphone." } },
            { "hintLiveMany", new[] { "{0} phones are connected.", "{0} téléphones sont connectés." } },
            { "stPortBusy", new[] { "Phones cannot connect", "Les téléphones ne peuvent pas se connecter" } },
            { "hintPortBusy", new[] { "Port {0} is used by another program.", "Le port {0} est utilisé par un autre programme." } },
            { "pairCode", new[] { "Pairing code", "Code d'appairage" } },
            { "newCode", new[] { "New code", "Nouveau code" } },
            { "thisPc", new[] { "This PC: {0}", "Ce PC : {0}" } },
            { "noNetwork", new[] { "No network found", "Aucun réseau trouvé" } },
            { "phones", new[] { "Virtual phones", "Téléphones virtuels" } },
            { "new", new[] { "New", "Nouveau" } },
            { "empty", new[] { "No virtual phone yet", "Aucun téléphone virtuel" } },
            { "stateOff", new[] { "Off", "Éteint" } },
            { "stateStarting", new[] { "Starting", "Démarrage" } },
            { "stateOn", new[] { "Running", "Allumé" } },
            { "stateStopping", new[] { "Stopping", "Arrêt" } },
            { "stateInUse", new[] { "On your phone", "Sur votre téléphone" } },
            { "stateDownload", new[] { "Downloading {0} %", "Téléchargement {0} %" } },
            { "stateInstall", new[] { "Installing", "Installation" } },
            { "start", new[] { "Start", "Démarrer" } },
            { "stop", new[] { "Stop", "Arrêter" } },
            { "cancel", new[] { "Cancel", "Annuler" } },
            { "delete", new[] { "Delete", "Supprimer" } },
            { "openFolder", new[] { "Open its folder", "Ouvrir son dossier" } },
            { "confirmDelete", new[] { "Delete {0}? Its apps and data will be erased.", "Supprimer {0} ? Ses applis et données seront effacées." } },
            { "otherEmulator", new[] { "Found on this PC", "Trouvé sur ce PC" } },
            { "playStore", new[] { "Play Store", "Play Store" } },
            { "createTitle", new[] { "New virtual phone", "Nouveau téléphone virtuel" } },
            { "name", new[] { "Name", "Nom" } },
            { "version", new[] { "Android version", "Version d'Android" } },
            { "withPlay", new[] { "Google Play Store", "Google Play Store" } },
            { "withPlayHint", new[] { "Install apps from the Play Store.", "Installez des applis depuis le Play Store." } },
            { "power", new[] { "Power", "Puissance" } },
            { "light", new[] { "Light", "Léger" } },
            { "balanced", new[] { "Balanced", "Équilibré" } },
            { "strong", new[] { "Strong", "Puissant" } },
            { "storage", new[] { "Storage", "Stockage" } },
            { "download", new[] { "Downloads about {0} the first time.", "Télécharge environ {0} la première fois." } },
            { "noDownload", new[] { "Ready to create, nothing to download.", "Prêt, rien à télécharger." } },
            { "create", new[] { "Create", "Créer" } },
            { "setupTitle", new[] { "Android emulator", "Émulateur Android" } },
            { "setupHint", new[] { "About 450 MB from Google. Installing it means you accept the Android SDK License.", "Environ 450 Mo depuis Google. L'installer signifie accepter la licence du SDK Android." } },
            { "install", new[] { "Install", "Installer" } },
            { "readLicense", new[] { "Read the license", "Lire la licence" } },
            { "errNoTools", new[] { "The Android emulator is not installed.", "L'émulateur Android n'est pas installé." } },
            { "errNoImage", new[] { "The Android system for this phone is missing.", "Le système Android de ce téléphone est manquant." } },
            { "errEmulator", new[] { "The emulator stopped while starting. See the logs.", "L'émulateur s'est arrêté au démarrage. Voir les logs." } },
            { "errTimeout", new[] { "The virtual phone took too long to start.", "Le téléphone virtuel a mis trop de temps à démarrer." } },
            { "errOffline", new[] { "This phone is not running.", "Ce téléphone n'est pas allumé." } },
            { "errDownload", new[] { "Download failed: {0}", "Échec du téléchargement : {0}" } },
            { "language", new[] { "Language", "Langue" } },
            { "theme", new[] { "Theme", "Thème" } },
            { "themeLight", new[] { "Light", "Clair" } },
            { "themeSystem", new[] { "System", "Système" } },
            { "themeDark", new[] { "Dark", "Sombre" } },
            { "startup", new[] { "Start with Windows", "Démarrer avec Windows" } },
            { "startLast", new[] { "Start the last used phone", "Démarrer le dernier téléphone utilisé" } },
            { "stopOnQuit", new[] { "Turn phones off when quitting", "Éteindre les téléphones en quittant" } },
            { "showWindow", new[] { "Show Android on this PC too", "Afficher Android aussi sur ce PC" } },
            { "findOthers", new[] { "Find MuMu Player and other emulators", "Trouver MuMu Player et autres émulateurs" } },
            { "logs", new[] { "Open logs folder", "Ouvrir le dossier des logs" } },
            { "forget", new[] { "Forget paired phones ({0})", "Oublier les téléphones ({0})" } },
            { "firewall", new[] { "Allow phones in the firewall", "Autoriser dans le pare-feu" } },
            { "firewallOk", new[] { "Firewall ready", "Pare-feu prêt" } },
            { "versionLabel", new[] { "Version {0}", "Version {0}" } },
            { "about", new[] { "Your Android phone, running on this PC. Open it from your phone like a second phone.", "Votre téléphone Android, sur ce PC. Ouvrez-le depuis votre téléphone comme un second téléphone." } },
            { "createdBy", new[] { "Created by NovaFox", "Créé par NovaFox" } },
            { "menuOpen", new[] { "Open Twinphone", "Ouvrir Twinphone" } },
            { "menuQuit", new[] { "Quit", "Quitter" } },
            { "menuStart", new[] { "Start {0}", "Démarrer {0}" } },
            { "menuStop", new[] { "Stop {0}", "Arrêter {0}" } },
            { "balloonPaired", new[] { "{0} is now paired.", "{0} est maintenant appairé." } },
            { "stateChecking", new[] { "Checking", "Vérification" } },
            { "wReady", new[] { "Your Android phone, running on this PC.", "Votre téléphone Android, sur ce PC." } },
            { "wRunning", new[] { "Already running, next to the clock.", "Déjà ouvert, à côté de l'horloge." } },
            { "wDesktop", new[] { "Shortcut on the desktop", "Raccourci sur le bureau" } },
            { "wStartMenu", new[] { "Shortcut in the Start menu", "Raccourci dans le menu Démarrer" } },
            { "wHint", new[] { "Open Twinphone.cmd again to change this.", "Rouvrez Twinphone.cmd pour changer ces choix." } },
            { "wLaunch", new[] { "Launch Twinphone", "Lancer Twinphone" } },
            { "wSave", new[] { "Save only", "Enregistrer" } },
            { "wStop", new[] { "Stop", "Arrêter" } },
            { "wError", new[] { "The shortcuts could not be updated: {0}", "Les raccourcis n'ont pas pu être modifiés : {0}" } },
            { "quitting", new[] { "Turning off the virtual phones", "Extinction des téléphones virtuels" } },
        };

        public static string T(string key)
        {
            string[] v;
            if (!texts.TryGetValue(key, out v)) return key;
            return Lang == "fr" ? v[1] : v[0];
        }

        public static string F(string key, params object[] args)
        {
            return string.Format(T(key), args);
        }
    }
}
