import { application } from "./application"

import AutosubmitController from "./autosubmit_controller"
import DeweyController from "./dewey_controller"
import LikeController from "./like_controller"
import OfflineStatusController from "./offline_status_controller"
import PwaController from "./pwa_controller"
import ScannerController from "./scanner_controller"
import ToastController from "./toast_controller"

application.register("autosubmit", AutosubmitController)
application.register("dewey", DeweyController)
application.register("like", LikeController)
application.register("offline-status", OfflineStatusController)
application.register("pwa", PwaController)
application.register("scanner", ScannerController)
application.register("toast", ToastController)
