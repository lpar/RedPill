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

import Foundation
import OpenGL.GL

private var errorCount = 0
private var logCount = 0

// The main change between this function and the Apple sample version is that
// this one counts the number of errors, and silently ignores errors
// after the first three.
// This is because some users discovered that RedPill would report GL
// errors *even when everything worked fine*, and their system log would
// get filled up with 30 lines of error text every second until it ate
// all available disk space. Ouch!
// Marked deprecated only so that its OpenGL calls don't each raise a warning.
// OpenGL is deprecated but still works.
@available(macOS, deprecated: 10.14)
func checkGLError(_ function: String, _ note: String) {
   let error = glGetError()
   if error != 0 && errorCount < 4 {
      errorCount += 1
      NSLog("%@", "\(function).\(note): OpenGL error \(error)")
   }
}

func logError(_ function: String, _ note: String) {
   if logCount < 4 {
      logCount += 1
      NSLog("%@", "\(function): \(note)")
   }
}
