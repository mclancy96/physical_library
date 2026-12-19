import { Html5Qrcode, Html5QrcodeSupportedFormats } from "html5-qrcode"

// Camera barcode scanner for book ISBNs (EAN-13 starting 978/979, plus older UPC/EAN-10 style codes).
export function isbnFromBarcode(text) {
  const digits = String(text).toUpperCase().replace(/[^0-9X]/g, "")
  if (/^97[89]\d{10}$/.test(digits) || /^\d{9}[\dX]$/.test(digits)) return digits
  return null
}

export class BarcodeScanner {
  constructor(element, onIsbn) {
    this.element = element
    this.onIsbn = onIsbn
    this.scanner = null
    this.lastCode = null
  }

  async start() {
    if (!this.element.id) this.element.id = `scanner-${Math.random().toString(36).slice(2)}`
    this.scanner = new Html5Qrcode(this.element.id, {
      formatsToSupport: [Html5QrcodeSupportedFormats.EAN_13, Html5QrcodeSupportedFormats.EAN_8, Html5QrcodeSupportedFormats.UPC_A, Html5QrcodeSupportedFormats.CODE_128],
      useBarCodeDetectorIfSupported: true,
      verbose: false
    })
    await this.scanner.start(
      { facingMode: "environment" },
      { fps: 10, qrbox: (w, h) => ({ width: Math.min(w * 0.9, 360), height: Math.min(h * 0.5, 160) }) },
      (text) => {
        const isbn = isbnFromBarcode(text)
        if (!isbn || isbn === this.lastCode) return
        this.lastCode = isbn
        if (navigator.vibrate) navigator.vibrate(60)
        this.onIsbn(isbn)
      },
      () => {}
    )
  }

  async stop() {
    if (this.scanner?.isScanning) await this.scanner.stop().catch(() => {})
    this.scanner?.clear()
    this.scanner = null
    this.lastCode = null
  }

  resume() { this.lastCode = null }
}
