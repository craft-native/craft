/**
 * Craft Page Printing & Native PDF API
 *
 * Trigger OS print dialogs, export the current webview page to a PDF file,
 * and inspect PDF documents (page count & text extraction) via PDFKit.
 *
 * @module craft-native/api/printing
 */

import { getBridge } from '../bridge/core.js'

function getCraft(): Record<string, any> | null {
  if (typeof window !== 'undefined' && (window as any).craft) {
    return (window as any).craft as Record<string, any>
  }
  return null
}

/**
 * Open the native print dialog for the current page.
 * Falls back to `window.print()` in standard web browsers.
 */
export async function printPage(): Promise<void> {
  const native = getCraft()?.printing
  if (native?.print) {
    await native.print()
    return
  }
  if (getCraft()) {
    await getBridge().request('printing.print')
    return
  }
  if (typeof window !== 'undefined' && typeof window.print === 'function') {
    window.print()
  }
}

/**
 * Render the current webview page to a PDF file at `outputPath`.
 */
export async function printToPDF(outputPath: string): Promise<unknown> {
  const native = getCraft()?.printing
  if (native?.printToPDF) {
    return native.printToPDF(outputPath)
  }
  return getBridge().request('printing.printToPDF', { path: outputPath })
}

export interface PrintingAPI {
  print: typeof printPage
  printToPDF: typeof printToPDF
}

export const printing: PrintingAPI = {
  print: printPage,
  printToPDF,
}

/**
 * Count the number of pages in a local PDF document.
 */
export async function countPdfPages(path: string): Promise<number> {
  const native = getCraft()?.pdf
  if (native?.countPages) {
    return Number(await native.countPages(path)) || 0
  }
  const res = await getBridge().request<{ path: string }, { pages?: number } | number>('pdf.countPages', { path })
  return typeof res === 'number' ? res : (Number(res?.pages) || 0)
}

/**
 * Extract plain text content from a local PDF document.
 */
export async function extractPdfText(path: string): Promise<string> {
  const native = getCraft()?.pdf
  if (native?.extractText) {
    const text = await native.extractText(path)
    return typeof text === 'string' ? text : ''
  }
  const res = await getBridge().request<{ path: string }, { text?: string } | string>('pdf.extractText', { path })
  return typeof res === 'string' ? res : (res?.text ?? '')
}

export interface PdfAPI {
  countPages: typeof countPdfPages
  extractText: typeof extractPdfText
}

export const pdf: PdfAPI = {
  countPages: countPdfPages,
  extractText: extractPdfText,
}

export default printing
