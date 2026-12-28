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

// Some useful constants and functions used in various places in the code.
// Random values and constants are Doubles, narrowed to Float only where a result
// is stored, which keeps the arithmetic the same as the original C.

/// Random integer from 0 up to, but not including, the bound
func randomInt(_ bound: Int) -> Int {
   Int.random(in: 0..<bound)
}

/// Random float from 0.0 to 1.0
func randomFloat01() -> Double {
   Double(randomInt(100)) / 100.0
}

/// Random float from -1.0 to 1.0
func randomFloat11() -> Double {
   Double(randomInt(200)) / 100.0 - 1.0
}

// Near and far clipping planes, cm from the user's eye
let clipNear: Double = 40.0
let clipFar: Double = 250.0

// Field of view in degrees
let fieldOfView: Double = 45.0
// Tangent of half that value, used for calculating coordinate ranges
let tanFOV: Double = 0.4142

// Integer number of glyphs in the texture pixmap
// The pixmap is an 8x8 grid, glyph 0 = top left, and should be empty space
// Each square of the grid is 32x32 and contains one glyph
// Not all squares need to be filled
let numberOfGlyphs = 64

// Cell spacing in strips is multiplied by this, to pull them apart a bit
let quadSquishFactor: Double = 1.02
