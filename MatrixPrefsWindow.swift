// This file is part of Red Pill
// A 3D OpenGL "Matrix" screensaver for Mac OS X
// Copyright (C) 2002, 2003 mathew <meta@pobox.com>
//
// Converted to Swift and updated for current versions of macOS, December 2026.
//
// Red Pill is free software; you can redistribute it and/or modify
// it under the terms of the GNU General Public License as published by
// the Free Software Foundation; either version 3 of the License, or
// (at your option) any later version.
//
// This program is distributed in the hope that it will be useful,
// but WITHOUT ANY WARRANTY; without even the implied warranty of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
// GNU General Public License for more details.
//
// You should have received a copy of the GNU General Public License
// along with this program; if not, write to the Free Software
// Foundation, Inc., 59 Temple Place, Suite 330, Boston, MA  02111-1307  USA
// or visit <URL:http://www.fsf.org/>

import AppKit
import ScreenSaver

/// Preference keys, with the default for each.
/// Since the screensaver parameters are mostly between 0 and something < 1 internally,
/// and UI sliders only have a resolution of 0.1, they are all multiplied by 100,
/// so 0.15 becomes 15.
enum Preference: String, CaseIterable {
   case strips, velocity, depth, cycling, falling, cursor, fog, topstart, mainonly, spoon

   var defaultValue: String {
      switch self {
      case .strips: return "50"
      case .velocity: return "40"
      case .depth: return "200"
      case .cycling: return "5"
      case .falling: return "2"
      case .cursor: return "10"
      case .fog: return "15"
      case .topstart: return "YES"
      case .mainonly, .spoon: return "NO"
      }
   }

   /// The saved preferences for this screensaver, with defaults registered
   static func store() -> ScreenSaverDefaults? {
      guard let identifier = Bundle(for: MatrixPrefsWindow.self).bundleIdentifier,
            let defaults = ScreenSaverDefaults(forModuleWithName: identifier) else {
         logError("store", "Unable to open preferences.")
         return nil
      }
      defaults.register(defaults: Dictionary(uniqueKeysWithValues:
         allCases.map { ($0.rawValue, $0.defaultValue as Any) }))
      return defaults
   }
}

extension Notification.Name {
   /// Notification to send the main object
   static let preferencesChanged = Notification.Name("PreferencesChanged")
}

// The name must match the File's Owner class in Matrix.nib
@objc(MatrixPrefsWindow)
final class MatrixPrefsWindow: NSWindowController {
   @IBOutlet private var strips: NSSlider!
   @IBOutlet private var velocity: NSSlider!
   @IBOutlet private var depth: NSSlider!
   @IBOutlet private var cycling: NSSlider!
   @IBOutlet private var falling: NSSlider!
   @IBOutlet private var cursor: NSSlider!
   @IBOutlet private var fog: NSSlider!
   @IBOutlet private var topstart: NSButton!
   @IBOutlet private var mainonly: NSButton!
   @IBOutlet private var spoon: NSButton!
   @IBOutlet private var version: NSTextField!

   private var sliders: [(NSSlider, Preference)] {
      [(strips, .strips), (velocity, .velocity), (depth, .depth), (cycling, .cycling),
       (falling, .falling), (cursor, .cursor), (fog, .fog)]
   }

   private var checkboxes: [(NSButton, Preference)] {
      [(topstart, .topstart), (mainonly, .mainonly)]
   }

   // Set the controls from the saved preferences
   func loadControls() {
      guard let defaults = Preference.store() else { return }
      for (slider, key) in sliders {
         slider.floatValue = defaults.float(forKey: key.rawValue)
      }
      for (checkbox, key) in checkboxes {
         checkbox.state = defaults.bool(forKey: key.rawValue) ? .on : .off
      }
      // Find out version from bundle
      let info = Bundle(for: MatrixPrefsWindow.self).infoDictionary
      version.stringValue = info?["CFBundleShortVersionString"] as? String ?? ""
      spoon.state = .off
      // Hide spoon mode most of the time
      spoon.isTransparent = randomInt(5) != 3
   }

   // Reset the values of the controls to their defaults
   @IBAction func reset(_ sender: Any?) {
      for (slider, key) in sliders {
         slider.floatValue = Float(key.defaultValue) ?? 0
      }
      for (checkbox, key) in checkboxes {
         checkbox.state = (key.defaultValue as NSString).boolValue ? .on : .off
      }
   }

   // The About button takes them to a web site
   @IBAction func about(_ sender: Any?) {
      if let url = URL(string: "http://meta.ath0.com/redpill/") {
         NSWorkspace.shared.open(url)
      }
   }

   @IBAction func cancel(_ sender: Any?) {
      dismissSheet()
   }

   @IBAction func spoonclick(_ sender: Any?) {
      spoon.isTransparent = false
   }

   @IBAction func ok(_ sender: Any?) {
      guard let defaults = Preference.store() else {
         dismissSheet()
         return
      }
      // Set values based on new positions and states of UI elements
      for (slider, key) in sliders {
         defaults.set(slider.floatValue, forKey: key.rawValue)
      }
      for (checkbox, key) in checkboxes {
         defaults.set(checkbox.state == .on, forKey: key.rawValue)
      }
      // Plug web site if user selects spoon mode
      if spoon.state == .on {
         let alert = NSAlert()
         alert.messageText = "Realize"
         alert.informativeText = "There is no spoon."
         alert.runModal()
         about(sender)
      }
      // Update to disk
      defaults.synchronize()

      // Tell the main screensaver loop to reload the preferences
      NotificationCenter.default.post(name: .preferencesChanged, object: nil)

      dismissSheet()
   }

   private func dismissSheet() {
      guard let sheet = window else { return }
      if let parent = sheet.sheetParent {
         parent.endSheet(sheet)
      } else {
         sheet.close()
      }
   }
}
