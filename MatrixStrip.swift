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

import OpenGL.GL

// Given bottom,left coordinates of a 32x32 square within a 256x256 texture,
// this is the amount to add to both coordinates to get the top,right pixel
// of the same texture. It's equal to 31.0 / 256.0.
private let glyphTextureSize = 0.121

// MatrixStrip implements a single "particle" object consisting of a strip of
// animated "Matrix code" style glyphs
// Marked deprecated only so that its OpenGL calls don't each raise a warning.
// OpenGL is deprecated but still works.
@available(macOS, deprecated: 10.14)
final class MatrixStrip {
   // Location of strip
   private let myX: Float
   private let myY: Float
   private(set) var z: Float
   // Position of the cursor which writes/erases glyphs, as a cell number
   private var cursorPos = 1
   // Offset upwards from 0.0 to 1.0 of a cell, to allow for motion slower than 1 cell per animation frame
   private var cursorOffset: Float = 1.0
   // State the cursor writes when writing
   private var cursorState = 0
   // Whether the cursor is drawing or erasing
   private var cursorDrawing = false
   // The cursor glyph
   private var cursorGlyph = 0
   // Number of cells in strip
   private let stripSize: Int
   // Array of cell states
   private var cellState: [Int]
   // Array of glyphs in cells
   private var cellContents: [Int]
   // OpenGL arrays: texture coordinates, quad vertices and color vertices
   private var textureArray: [Float]
   private var quadArray: [Float]
   private var colorArray: [Float]
   // The tweakable parameters which alter the behavior of the strip
   private let params: MatrixStripParams
   // Internal counter used to reduce the animation speed of living cells
   private var frameCounter = 0
   // Internal float used to animate the colors
   private var startColor: Float = 0.2
   // The first and last visible cells that need to be drawn
   private var firstVisibleCell = -1
   private var lastVisibleCell = -1

   // Initialize with top left corner at given position
   init(cells: Int, x: Float, y: Float, z: Float, params: MatrixStripParams) {
      myX = x
      myY = y
      self.z = z
      stripSize = cells
      self.params = params
      cellState = Array(repeating: 0, count: cells) // Empty
      cellContents = Array(repeating: 0, count: cells) // Space
      // Each cell needs four x,y texture vertex coordinates,
      textureArray = Array(repeating: 0, count: cells * 4 * 2)
      // four x,y,z quad vertex coordinates
      quadArray = Array(repeating: 0, count: cells * 4 * 3)
      // and four r,g,b,a color values
      colorArray = Array(repeating: 0, count: cells * 4 * 4)
      // Initialize the cursor. The order matters: the first state is picked
      // before drawing starts, and the first glyph after.
      randomizeCursorState(after: -1)
      cursorDrawing = true
      randomizeCursorGlyph()
      // Create the strip of quads
      computeQuadVertices()
   }

   // Pick a random glyph for the cursor
   private func randomizeCursorGlyph() {
      cursorGlyph = cursorDrawing ? 1 + randomInt(params.numGlyphs - 1) : 0
   }

   // Change the cursor's state between drawing live cells, drawing static cells,
   // and drawing blanks, using a simple state machine. Pass -1 to start from scratch.
   private func randomizeCursorState(after current: Int) {
      if current == 0 {
         // Cursor is drawing empty space
         // Next state is either draw-live or draw-static
         let live = randomInt(params.cursorLiveProbability + params.cursorStaticProbability)
            < params.cursorLiveProbability
         cursorState = live ? randomInt(params.maxCellLife) : 1
      } else if current == 1 {
         // Cursor is drawing static cells
         // Next state is either draw-live or draw-empty-space
         let live = randomInt(params.cursorLiveProbability + params.cursorEmptyProbability)
            < params.cursorLiveProbability
         cursorState = live ? randomInt(params.maxCellLife) : 0
      } else if current > 1 {
         // Cursor is drawing live cells
         // Next state is either draw-static or draw-empty-space
         cursorState = randomInt(params.cursorStaticProbability + params.cursorEmptyProbability)
            < params.cursorStaticProbability ? 1 : 0
      } else {
         // Pick a state completely at random
         let pick = randomInt(params.cursorStaticProbability + params.cursorEmptyProbability
            + params.cursorLiveProbability)
         if pick < params.cursorEmptyProbability {
            cursorState = 0
         } else if pick < params.cursorEmptyProbability + params.cursorStaticProbability {
            cursorState = 1
         } else {
            cursorState = randomInt(params.maxCellLife)
         }
      }
   }

   // Set the four vertices of a cell's quad, given its bottom left corner
   private func setQuad(_ cell: Int, x: Float, y: Float, z: Float) {
      let size = params.cellSize
      let base = 12 * cell
      // Bottom left vertex
      quadArray[base + 0] = x
      quadArray[base + 1] = y
      quadArray[base + 2] = z
      // Bottom right vertex
      quadArray[base + 3] = x + size
      quadArray[base + 4] = y
      quadArray[base + 5] = z
      // Top right vertex
      quadArray[base + 6] = x + size
      quadArray[base + 7] = y + size
      quadArray[base + 8] = z
      // Top left vertex
      quadArray[base + 9] = x
      quadArray[base + 10] = y + size
      quadArray[base + 11] = z
   }

   // Compute the entire array of quad vertices
   private func computeQuadVertices() {
      let minY = Float(Double(z) * tanFOV)
      let maxY = -minY
      let size = params.cellSize
      firstVisibleCell = -1
      lastVisibleCell = -1
      for i in 0..<stripSize {
         // Compute bottom y coord of cell
         let bottom = Float(Double(myY) - quadSquishFactor * Double(size) * Double(i))
         // Record the first cell that is at least partially on screen
         if bottom < maxY && firstVisibleCell == -1 {
            firstVisibleCell = i
         }
         // and the last
         if bottom + size < minY && lastVisibleCell == -1 {
            lastVisibleCell = i - 1
         }
         setQuad(i, x: myX, y: bottom, z: z)
      }
      // Check for case where all cells are above bottom of screen
      if lastVisibleCell == -1 {
         lastVisibleCell = stripSize
      }
   }

   // Set the color of all four corners of a cell
   private func setColor(_ cell: Int, red: Float, green: Float, blue: Float, alpha: Float) {
      for corner in 0..<4 {
         let base = 16 * cell + 4 * corner
         colorArray[base + 0] = red
         colorArray[base + 1] = green
         colorArray[base + 2] = blue
         colorArray[base + 3] = alpha
      }
   }

   // Color a cell with a shade of green
   private func setGreen(_ cell: Int, level: Float) {
      let empty = cellState[cell] == 0
      // Cells which are very bright are slightly whitened
      let white: Float = (Double(level) > 0.7 && !empty) ? Float(Double(level) - 0.6) : 0.0
      // Transparent if cell is empty, otherwise opaque
      setColor(cell, red: white, green: empty ? 0.0 : level, blue: white, alpha: empty ? 0.0 : 1.0)
   }

   // Compute the new state of the color vertices
   private func computeColorVertices() {
      let step = params.colorCycleSpeed
      // First, run down the strip cycling colors to bright then back to dark
      var level = startColor
      let count = cursorDrawing ? cursorPos : stripSize
      for i in 0..<count {
         setGreen(i, level: level)
         level += step
         if level > 1.0 {
            level = 0.2
         }
      }
      // Cycle the start color used above, to make the colors appear to fall
      startColor -= params.colorFallSpeed
      if Double(startColor) < 0.2 {
         startColor = 1.0
      }

      // If the cursor's drawing, work up from its position making sure the cells aren't too dark
      if cursorDrawing {
         var glow: Float = 0.8
         var i = cursorPos - 1
         while i >= 0 && Double(glow) > 0.2 {
            // If there's some cursor-imparted glow left, use it.
            // The test looks at the green of the cell below (i + 1), as the original did;
            // testing cell i itself would change the look of the trail.
            if colorArray[16 * (i + 1) + 1] < glow {
               setGreen(i, level: glow)
            }
            glow -= step
            i -= 1
         }
      }
   }

   // Compute the texture coordinates for a single cell of the texture coord array
   private func computeTextureVertices(_ cell: Int) {
      let glyph = cellContents[cell]
      // Work out the X and Y positions of the glyph in the texture
      let tx = Float((glyph * 32) % 256) / 256.0
      let ty = Float(224 - 32 * ((glyph * 32) / 256) + 1) / 256.0
      let base = 8 * cell
      // Bottom left
      textureArray[base + 0] = tx
      textureArray[base + 1] = ty
      // Bottom right
      let right = Float(Double(tx) + glyphTextureSize)
      let top = Float(Double(ty) + glyphTextureSize)
      textureArray[base + 2] = right
      textureArray[base + 3] = ty
      // Top right
      textureArray[base + 4] = right
      textureArray[base + 5] = top
      // Top left
      textureArray[base + 6] = tx
      textureArray[base + 7] = top
   }

   // Compute quad, color and texture vertices for the cursor, bumped up by the current offset
   private func computeCursor() {
      // Bright white at all four corners if drawing, else black
      let shade: Float = cursorDrawing ? 1.0 : 0.0
      setColor(cursorPos, red: shade, green: shade, blue: shade, alpha: 1.0)
      // Position is like for a regular cell, but bumped up by offset * cell height,
      // measured from the top quad
      let x = quadArray[0]
      let y = quadArray[1]
      let depth = quadArray[2]
      let bottom = Float(Double(y)
         - quadSquishFactor * Double(params.cellSize) * Double(Float(cursorPos) - cursorOffset))
      setQuad(cursorPos, x: x, y: bottom, z: depth)
      cellContents[cursorPos] = cursorGlyph
      computeTextureVertices(cursorPos)
   }

   // Issue GL calls to draw the strip.
   // Assumes context has been set up appropriately and the vertex, color and
   // texture coordinate arrays have been enabled.
   func draw() {
      // Work out the last cell we actually need to draw
      let lastCell = min(cursorDrawing ? cursorPos : stripSize - 1, lastVisibleCell)
      let first = firstVisibleCell * 4
      let count = (1 + lastCell - firstVisibleCell) * 4
      if count <= 0 || first < 0 {
         // Nothing is on screen
         return
      }
      // The pointers are only valid inside these closures, so draw inside them
      quadArray.withUnsafeBufferPointer { quads in
         colorArray.withUnsafeBufferPointer { colors in
            textureArray.withUnsafeBufferPointer { textures in
               glVertexPointer(3, GLenum(GL_FLOAT), 0, quads.baseAddress)
               checkGLError("draw", "glVertexPointer")
               glColorPointer(4, GLenum(GL_FLOAT), 0, colors.baseAddress)
               checkGLError("draw", "glColorPointer")
               glTexCoordPointer(2, GLenum(GL_FLOAT), 0, textures.baseAddress)
               checkGLError("draw", "glTexCoordPointer")
               // Now go draw all array elements from the first visible cell to the last
               glDrawArrays(GLenum(GL_QUADS), GLint(first), GLsizei(count))
               checkGLError("draw", "glDrawArrays")
               if cursorDrawing {
                  drawTrails()
               }
            }
         }
      }
   }

   // Motion trails behind the falling cursor.
   // You don't consciously notice it, but it makes a big difference.
   private func drawTrails() {
      let jitter = Float(0.75 * Double(params.cursorSpeed) * Double(params.cellSize))
      glDisableClientState(GLenum(GL_COLOR_ARRAY))
      checkGLError("drawTrails", "glDisableClientState(GL_COLOR_ARRAY)")
      for i in 0..<3 {
         let tenths = Float(Double(Float(i)) * 0.1)
         glTranslatef(0.0, jitter, 0.0) // jitter translation matrix up a bit
         checkGLError("drawTrails", "glTranslatef")
         let white = Float(1.0 - Double(tenths))
         glColor4f(white, white, white, Float(0.5 - Double(tenths)))
         checkGLError("drawTrails", "glColor4f")
         glDrawArrays(GLenum(GL_QUADS), GLint(4 * cursorPos), 4)
         checkGLError("drawTrails", "glDrawArrays")
      }
      glEnableClientState(GLenum(GL_COLOR_ARRAY))
      checkGLError("drawTrails", "glEnableClientState(GL_COLOR_ARRAY)")
      glTranslatef(0.0, -3 * jitter, 0.0) // translate back again
      checkGLError("drawTrails", "glTranslatef")
   }

   // Animate the strip, return true if the entire lifecycle of this strip is complete
   func animateIsComplete() -> Bool {
      // First, are we about to splat into the screen?
      let nearFront = (-z - params.minDepth) < 5.0
      if nearFront {
         // If so, we want a 1.0 probability of the cells being dead by the time they move the last 5.0
         let zapChance = Float(1.0 / (5.0 / Double(params.driftSpeed)))
         // Zap some random cells
         for c in (0..<stripSize).reversed() where randomFloat01() < Double(zapChance) {
            cellState[c] = 0
            cellContents[c] = 0
            computeTextureVertices(c)
         }
      }
      // Now for normal movement. Move the cursor down.
      cursorOffset -= params.cursorSpeed
      if cursorOffset < 0 {
         cursorOffset = 1.0
         // Cursor has fallen to the bottom of its cell.
         // Paint the cell with whatever is appropriate for the cursor mode
         if cursorDrawing {
            cellState[cursorPos] = cursorState
            cellContents[cursorPos] = cursorGlyph
            computeTextureVertices(cursorPos)
            // Move the cursor down a cell
            cursorPos += 1
            // Should we change the cursor's draw state?
            if randomInt(100) < params.cursorChangeProbability {
               randomizeCursorState(after: cursorState)
            }
         } else {
            // We're in erase-only mode
            cellState[cursorPos] = 0
            cellContents[cursorPos] = 0
            computeTextureVertices(cursorPos)
            cursorPos += 1
         }
      }
      // When we get to the bottom of the strip or the screen, see if we're in draw mode.
      // If so, go into erase mode. If we're already in erase mode, we're done.
      let minY = Float(Double(z) * tanFOV)
      if cursorPos >= stripSize || quadArray[12 * cursorPos + 10] < minY {
         if cursorDrawing {
            cursorPos = 0
            cursorDrawing = false
         } else {
            return true
         }
      }
      let frame = frameCounter
      frameCounter += 1
      if frame == params.framesPerLivingCellChange {
         frameCounter = 0
         randomizeCursorGlyph()
         animateCells(nearFront: nearFront)
      }
      // Generate color vertices
      computeColorVertices()
      // Move the strip towards the viewer
      z += params.driftSpeed
      if -z < params.minDepth {
         return true
      }
      // If we fell off the sides of the screen, we're done
      let maxX = Float(Double(-z) * tanFOV * Double(params.aspectRatio))
      let cursorLeft = quadArray[12 * cursorPos + 9] // Top left x
      let cursorRight = quadArray[12 * cursorPos + 6] // Top right x
      if cursorLeft > maxX || cursorRight < -maxX {
         return true
      }
      computeQuadVertices()
      computeCursor()
      // I'm not dead yet!
      return false
   }

   // Animate the cells based on their state.
   // Work from the bottom up, as some cells take their value from the cells above
   private func animateCells(nearFront: Bool) {
      for c in (0..<stripSize).reversed() {
         guard cellState[c] > 1 || (nearFront && cellState[c] > 0) else { continue }
         // Animated cell, will change glyph.
         // The top cell, and cells below one which isn't alive, get a random value
         if c == 0 || cellState[c - 1] <= 1 {
            cellContents[c] = 1 + randomInt(params.numGlyphs - 1)
         } else {
            // Otherwise give this one the value of the cell above
            cellContents[c] = cellContents[c - 1]
         }
         // Decrement state to age the cell
         cellState[c] = max(cellState[c] - 1, 0)
         // A cell is never less alive than the one below it
         if c < stripSize - 1 && cellState[c + 1] > cellState[c] {
            cellState[c] = cellState[c + 1]
         }
         // Recompute the cell's texture based on the new glyph contents
         computeTextureVertices(c)
      }
   }
}
