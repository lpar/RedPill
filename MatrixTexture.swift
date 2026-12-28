// This file is part of Red Pill
// A 3D OpenGL "Matrix" screensaver for Mac OS X
// Copyright (C) 2002-2005 mathew <meta@pobox.com>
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
import OpenGL.GL

// This code encapsulates all the ugly details of loading a texture from a graphics file
// into allocated memory, and converting it into the format needed by OpenGL.
// Marked deprecated only so that its OpenGL calls don't each raise a warning.
// OpenGL is deprecated but still works.
@available(macOS, deprecated: 10.14)
final class MatrixTexture {
   // OpenGL handle used to refer to texture
   private(set) var glTexture: GLuint = 0

   // Has the texture data been successfully loaded?
   private(set) var fileLoaded = false

   // View context to use for OpenGL operations
   private let glview: NSOpenGLView

   init(view: NSOpenGLView) {
      glview = view
   }

   deinit {
      // Unload the OpenGL texture
      glview.openGLContext?.makeCurrentContext()
      if glTexture != 0 {
         glDeleteTextures(1, &glTexture)
         checkGLError("deinit", "glDeleteTextures")
      }
   }

   // Load a bitmap from the bundle's Resources folder, then create an OpenGL texture from it.
   func load(fromFile filename: String) {
      guard let resources = Bundle(for: MatrixTexture.self).resourcePath else { return }
      let path = (resources as NSString).appendingPathComponent(filename)
      guard FileManager.default.fileExists(atPath: path) else { return }
      guard let image = NSImageRep(contentsOfFile: path) as? NSBitmapImageRep,
            let source = image.bitmapData else {
         logError("load", "could not read the image. Image file is broken?")
         return
      }

      // Work out format: 24 bit RGB, with or without alpha
      let format: Int32
      switch image.samplesPerPixel {
      case 3: format = GL_RGB
      case 4: format = GL_RGBA
      default:
         logError("load", "unrecognized bitmap format.")
         return
      }
      let width = image.pixelsWide
      let height = image.pixelsHigh
      let rowSize = image.bytesPerRow

      // Copy the image into the GL bitmap, flipping the rows top to bottom
      var data = [UInt8]()
      data.reserveCapacity(rowSize * height)
      for row in (0..<height).reversed() {
         data.append(contentsOf: UnsafeBufferPointer(start: source + row * rowSize, count: rowSize))
      }
      fileLoaded = true

      // Now create an OpenGL texture
      glview.openGLContext?.makeCurrentContext()
      if glTexture == 0 {
         // Find free texture slot
         glGenTextures(1, &glTexture)
         checkGLError("load", "glGenTextures")
      }
      glBindTexture(GLenum(GL_TEXTURE_2D), glTexture)
      checkGLError("load", "glBindTexture")
      glTexParameteri(GLenum(GL_TEXTURE_2D), GLenum(GL_TEXTURE_MAG_FILTER), GL_LINEAR)
      checkGLError("load", "glTexParameteri")
      glTexParameteri(GLenum(GL_TEXTURE_2D), GLenum(GL_TEXTURE_MIN_FILTER), GL_LINEAR)
      checkGLError("load", "glTexParameteri")
      // We want an INTENSITY texture where alpha = intensity of pixel
      // as we're modulating quads into letters of whatever color
      // and the source image is colored letters on black
      glTexImage2D(GLenum(GL_TEXTURE_2D), 0, GL_INTENSITY, GLsizei(width), GLsizei(height), 0,
                   GLenum(format), GLenum(GL_UNSIGNED_BYTE), data)
      checkGLError("load", "glTexImage2D")
   }
}
