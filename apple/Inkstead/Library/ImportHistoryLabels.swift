// SPDX-License-Identifier: GPL-3.0-or-later

import Foundation

enum ImportHistoryLabels {
    static func source(_ code: String) -> String.LocalizationValue {
        switch code {
        case "folder": "Folder"
        case "file": "File"
        case "archive": "Archive"
        case "encrypted_archive": "Encrypted archive"
        case "backup": "Backup"
        case "app_export": "App export"
        case "notebook": "Notebook"
        case "office": "Office document"
        case "pack": "Pack"
        case "pdf-notebook": "Notebook from PDF"
        case "pdf_export": "PDF export"
        case "recording": "Recording"
        case "spoken_recording": "Voice recording"
        case "web_page": "Web page"
        case "onenote": "OneNote"
        default: "Other import"
        }
    }

    static func state(_ code: String) -> String.LocalizationValue {
        switch code {
        case "complete": "Completed"
        case "interrupted": "Interrupted"
        case "running": "Importing"
        case "undoing": "Undo in progress"
        case "undone": "Undo finished"
        default: "Unknown status"
        }
    }

    static func issue(_ code: String) -> String.LocalizationValue {
        switch code {
        case "UnsafePath": "Unsafe paths skipped"
        case "Encrypted": "Password required"
        case "Unreadable": "Unreadable items"
        case "AppSettings": "Settings skipped"
        case "Trash": "Trash skipped"
        case "UnresolvedLink": "Links without a target"
        case "EncryptedText": "Encrypted text skipped"
        case "MissingAttachment": "Missing attachments"
        case "Unsupported": "Unsupported content"
        case "AppLink": "App links kept as text"
        default: "Other issues"
        }
    }
}
