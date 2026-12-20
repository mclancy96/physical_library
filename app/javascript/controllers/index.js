import { application } from "./application"

import BooksViewController from "./books_view_controller"
import AutosubmitController from "./autosubmit_controller"
import DeweyController from "./dewey_controller"
import DialogController from "./dialog_controller"
import LikeController from "./like_controller"
import MenuController from "./menu_controller"
import OfflineStatusController from "./offline_status_controller"
import PushController from "./push_controller"
import PwaController from "./pwa_controller"
import ScannerController from "./scanner_controller"
import RecordDropdownController from "./record_dropdown_controller"
import ToastController from "./toast_controller"
import ThemeController from "./theme_controller"

application.register("books-view", BooksViewController)
application.register("autosubmit", AutosubmitController)
application.register("dewey", DeweyController)
application.register("dialog", DialogController)
application.register("like", LikeController)
application.register("menu", MenuController)
application.register("offline-status", OfflineStatusController)
application.register("push", PushController)
application.register("pwa", PwaController)
application.register("scanner", ScannerController)
application.register("theme", ThemeController)
application.register("toast", ToastController)
application.register("record-dropdown", RecordDropdownController)
