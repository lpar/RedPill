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

/// The parameters which determine the animation behavior
struct MatrixStripParams {
   var cellSize: Float = 2.0 // size of the quad containing one glyph
   var maxCellLife = 120 // max lifetime of a living cell
   var numGlyphs = numberOfGlyphs // number of glyphs available in texture
   var cursorChangeProbability = 20 // percentage chance of cursor state change during drawing phase
   var cursorLiveProbability = 30 // relative amounts of time the cursor spends drawing live cells,
   var cursorStaticProbability = 30 // static cells,
   var cursorEmptyProbability = 10 // or empty space
   var framesPerLivingCellChange = 3 // how many 1/30ths of a second for each living cell to change glyph
   var cursorSpeed: Float = 0 // speed of cursor fall
   var maxDepth: Float = 0 // depth strips start at
   var minDepth = Float(clipNear) // depth at which strips are clipped away
   var maxStrips = 0 // how many do we want?
   // if we don't have enough stuff, what's the probability of adding more stuff
   // this animation frame? Changes to 1.0 after the first strip hits the front...
   var spawnChance: Float = 0.2
   var driftSpeed: Float = 0 // speed stuff drifts towards us at
   var aspectRatio: Float = 0 // we need this to work out when a strip falls off the sides of the visible area
   var minStartY: Float = 0 // 1.0 to start at top of screen, 0.0 to start at random point in top half
   var fogDensity: Float = 0 // 0 to 0.2, or you won't see anything
   var colorCycleSpeed: Float = 0 // color cycling speed
   var colorFallSpeed: Float = 0 // rate at which cycling colors fall
}
