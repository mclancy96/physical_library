// Offline view (served by the service worker when the NAS can't be reached).
import { Toast, Collapse } from "bootstrap"
import { start } from "./offline/app"

window.bootstrap = { Toast, Collapse }
start(document.getElementById("offline-app"))
