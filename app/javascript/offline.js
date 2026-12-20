// Offline view (served by the service worker when the NAS can't be reached).
import { start } from "./offline/app"

start(document.getElementById("offline-app"))
