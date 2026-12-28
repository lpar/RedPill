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
import OpenGL.GL
import ScreenSaver

// This is the main control object for the screensaver.
// It inherits from and implements the ScreenSaverView API.
// The name must match NSPrincipalClass in Info.plist.
// Marked deprecated only so that its OpenGL calls don't each raise a warning.
// OpenGL is deprecated but still works.
@available(macOS, deprecated: 10.14)
@objc(MatrixView)
final class MatrixView: ScreenSaverView {
   // The NSOpenGLView subclass where we draw the graphics
   private var glview: MatrixOpenGLView?

   // Flag to indicate GL has been initialized
   private var didGLinit = false

   // Flag for preference checkbox
   private var mainScreenOnly = false
   // and for whether we're running in the preview box
   private var isSmallPreview = false

   // Size in pixels of the current GL viewport
   private var viewportSize = NSSize.zero

   // Screen shape for which the "number of strips" preference is taken as is
   private let referenceAspectRatio: Float = 16.0 / 10.0
   // Shorter side, in points, of the largest screen on which glyphs scale with the screen
   private let referenceScreenSide: Float = 900

   // The screen aspect ratio, stored and used to compute the ranges of X and Y allowed at given depth
   private var aspectRatio: Float = 0

   // The texture containing the glyphs
   private var matrixGlyphs: MatrixTexture?

   // Array of strips of Matrix
   private var matrixStrips: [MatrixStrip] = []

   // Parameters for the animation. The ones which aren't editable in the dialog box
   // have their values in MatrixStripParams.
   private var saverParams = MatrixStripParams()

   // Preferences window
   private var prefsWindow: MatrixPrefsWindow?

   // MARK: - Core ScreenSaverView method implementations

   // Initialize a screensaver in the specified rectangular frame.
   // The frame may be a full screen, or a preview window.
   override init?(frame: NSRect, isPreview: Bool) {
      super.init(frame: frame, isPreview: isPreview)
      // macOS 14 and later can report full screen instances as previews,
      // so check the size as well
      isSmallPreview = isPreview && frame.size.width < 800

      loadDefaults(nil)

      // If we're running in preview mode, we need to set up a notification so the preferences dialog
      // can tell us when we need to reload our parameters to show the changes.
      // Note that the notification center should always be set up, otherwise it's possible to cause
      // race conditions that result in a crash by clicking buttons quickly and repeatedly.
      NotificationCenter.default.addObserver(self, selector: #selector(loadDefaults(_:)),
                                             name: .preferencesChanged, object: nil)

      // Double buffering is required: views are layer-backed on current macOS,
      // where single buffered drawing does not reliably reach the screen
      let attributes: [NSOpenGLPixelFormatAttribute] = [
         UInt32(NSOpenGLPFADoubleBuffer),
         UInt32(NSOpenGLPFAColorSize), 16,
         UInt32(NSOpenGLPFAAlphaSize), 8,
         0,
      ]
      guard let pixelFormat = NSOpenGLPixelFormat(attributes: attributes) else {
         logError("init", "Failed to create a suitable pixel format. Your graphics card can't cope with this screensaver, sorry.")
         return nil
      }

      // Create the GL view. We do the actual GL initialization calls later
      guard let view = MatrixOpenGLView(frame: bounds, pixelFormat: pixelFormat) else {
         logError("init", "Failed to initialize OpenGL. Not my fault.")
         return nil
      }
      glview = view
      // Make the GL view a subview of us, drawing at full Retina resolution
      view.autoresizingMask = [.width, .height]
      view.wantsBestResolutionOpenGLSurface = true
      addSubview(view)
      // Set the animation speed
      animationTimeInterval = 1 / 30.0

      // Since macOS 14 the legacyScreenSaver host does not call stopAnimation and
      // never releases old instances, so quit the host when the saver is dismissed
      if !isSmallPreview && ProcessInfo.processInfo.processName.hasPrefix("legacyScreenSaver") {
         DistributedNotificationCenter.default().addObserver(
            self, selector: #selector(screenSaverWillStop(_:)),
            name: Notification.Name("com.apple.screensaver.willstop"), object: nil,
            suspensionBehavior: .deliverImmediately)
      }
   }

   required init?(coder: NSCoder) {
      nil
   }

   deinit {
      NotificationCenter.default.removeObserver(self)
      DistributedNotificationCenter.default().removeObserver(self)
   }

   @objc private func screenSaverWillStop(_ notification: Notification) {
      exit(0)
   }

   // The "main screen only" option is for when OpenGL doesn't like running two monitors.
   // The main screen is the one whose origin is at zero.
   private var shouldAnimate: Bool {
      if !mainScreenOnly || isSmallPreview {
         return true
      }
      guard let screen = window?.screen else { return true }
      return screen.frame.origin == .zero
   }

   // Handle a change of preferences/configuration
   @objc private func loadDefaults(_ notification: Notification?) {
      guard let defaults = Preference.store() else { return }
      func value(_ key: Preference) -> Float {
         defaults.float(forKey: key.rawValue)
      }
      // Scale the values appropriately and set the saver parameters
      saverParams.maxStrips = Int(value(.strips))
      saverParams.driftSpeed = value(.velocity) / 100.0
      saverParams.maxDepth = value(.depth)
      saverParams.colorCycleSpeed = value(.cycling) / 100.0
      saverParams.colorFallSpeed = value(.falling) / 100.0
      saverParams.cursorSpeed = value(.cursor) / 100.0
      saverParams.fogDensity = value(.fog) / 100.0
      saverParams.minStartY = defaults.bool(forKey: Preference.topstart.rawValue) ? 1.0 : 0.0
      mainScreenOnly = defaults.bool(forKey: Preference.mainonly.rawValue)

      // If fog value is now zero, disable fog
      guard let context = glview?.openGLContext else { return }
      context.makeCurrentContext()
      applyFog()
   }

   override func startAnimation() {
      guard let glview else {
         logError("startAnimation", "OS called startAnimation before NSOpenGLView initialized. This should not happen.")
         return
      }
      // Allocate the texture storage object if necessary
      glview.openGLContext?.makeCurrentContext()
      let glyphs = matrixGlyphs ?? MatrixTexture(view: glview)
      matrixGlyphs = glyphs
      // Load and bind the texture bitmap
      if !glyphs.fileLoaded {
         glyphs.load(fromFile: "Glyphs.png")
      }
      super.startAnimation()
   }

   override func stopAnimation() {
      // Release the textures: very important!
      matrixGlyphs = nil
      super.stopAnimation()
   }

   override func animateOneFrame() {
      guard let glview else { return }

      // Anything to do?
      glview.isHidden = !shouldAnimate
      if glview.isHidden || bounds.size.height <= 0 {
         return
      }
      // New strips need the aspect ratio, which may not have been drawn yet
      aspectRatio = Float(bounds.size.width) / Float(bounds.size.height)
      saverParams.aspectRatio = aspectRatio

      // Unfortunately the OS calling "draw frame" before "initialize screensaver" happens quite a lot,
      // and shouldn't be reported as an error
      if matrixGlyphs == nil {
         return
      }

      // If the number of Matrix strips is less than the max, create another every now and again
      if matrixStrips.count < stripLimit && randomFloat01() < Double(saverParams.spawnChance) {
         spawnStrip()
      }
      // Animate all the strips, deleting those which have finished doing anything interesting
      var i = 0
      while i < matrixStrips.count {
         if matrixStrips[i].animateIsComplete() {
            matrixStrips.remove(at: i)
            // Plus we can now spawn new strips faster
            if saverParams.spawnChance < 1.0 {
               saverParams.spawnChance = Float(Double(saverParams.spawnChance) + 0.05)
            }
         } else {
            i += 1
         }
      }
      // Trigger a redraw
      glview.needsDisplay = true
   }

   // How much glyphs are enlarged on screens bigger than the reference one, if left
   // at the same fraction of the screen. Based on the shorter side, in points
   private var screenEnlargement: Float {
      max(1.0, Float(min(bounds.size.width, bounds.size.height)) / referenceScreenSide)
   }

   // Glyphs are sized relative to the shorter side of the screen, so that a monitor
   // turned on its side shows them at the same size as it would in landscape.
   // Beyond the reference size they stop growing, and larger screens show more of them
   private var glyphScale: Float {
      min(1.0, aspectRatio) / screenEnlargement
   }

   // Each screen has its own strips. Scale the number wanted by how many columns
   // of glyphs fit across this one, so that all screens look equally busy
   private var stripLimit: Int {
      let widthFactor = max(1.0, aspectRatio) / referenceAspectRatio * screenEnlargement
      return Int((Float(saverParams.maxStrips) * widthFactor).rounded())
   }

   private func spawnStrip() {
      // Copy the current parameters
      var tweaked = saverParams
      tweaked.cellSize = saverParams.cellSize * glyphScale
      // If the velocity is 0, we make the depth random.
      // Otherwise it is whatever the current parameters are, only negative (away from the viewer)
      let d = saverParams.driftSpeed == 0.0
         ? Float(-clipNear - randomFloat01() * (clipFar - clipNear))
         : -saverParams.maxDepth
      // Work out range of X and Y at that depth
      let ys = Float(Double(-d) * tanFOV)
      let xs = ys * aspectRatio
      // Position the strip
      let x = Float(Double(xs) * randomFloat11())
      let startY = saverParams.minStartY == 0.0 ? randomFloat01() : Double(saverParams.minStartY)
      let y = Float(Double(tweaked.cellSize) + Double(ys) * startY)
      // Work out how many cells it needs to cover the screen vertically
      let cells = Int(Double((y + ys) / tweaked.cellSize) / quadSquishFactor) + 2
      // Tweak the cursor speed a bit, randomly. The speed is in cells per frame, so
      // smaller cells need more of them to fall down the screen in the same time
      tweaked.cursorSpeed = Float(Double(saverParams.cursorSpeed) + 0.2 * randomFloat01()) / glyphScale
      // Now create a strip
      let strip = MatrixStrip(cells: cells, x: x, y: y, z: d, params: tweaked)
      if saverParams.driftSpeed == 0.0 {
         // In "zero velocity mode", we need to find the first strip that's in front of this one
         let index = matrixStrips.firstIndex { $0.z > d } ?? matrixStrips.count
         matrixStrips.insert(strip, at: index)
      } else {
         // In regular mode, strips are always added at the back
         matrixStrips.insert(strip, at: 0)
      }
   }

   // MARK: - Everything OpenGL

   private func applyFog() {
      if saverParams.fogDensity == 0.0 {
         glDisable(GLenum(GL_FOG))
         checkGLError("applyFog", "glDisable(GL_FOG)")
      } else {
         glEnable(GLenum(GL_FOG))
         checkGLError("applyFog", "glEnable(GL_FOG)")
      }
   }

   // Initialize OpenGL. The context must be current.
   private func initGL() {
      let fogColor: [GLfloat] = [0.0, 0.0, 0.0, 1.0]

      // All we need is flat shaded polygons
      glShadeModel(GLenum(GL_FLAT))
      checkGLError("initGL", "glShadeModel(GL_FLAT)")
      // Enable textures, use them to modulate the brightness of the pixels of the quads we draw
      glTexEnvf(GLenum(GL_TEXTURE_ENV), GLenum(GL_TEXTURE_ENV_MODE), GLfloat(GL_MODULATE))
      checkGLError("initGL", "glTexEnvf(GL_MODULATE)")
      glEnable(GLenum(GL_TEXTURE_2D))
      checkGLError("initGL", "glEnable(GL_TEXTURE_2D)")
      // Skip stuff that's almost black
      glAlphaFunc(GLenum(GL_GEQUAL), 0.0625)
      checkGLError("initGL", "glAlphaFunc(GL_GEQUAL, 0.0625)")
      // Set up the blending function for drawing the text quads
      glEnable(GLenum(GL_BLEND))
      checkGLError("initGL", "glEnable(GL_BLEND)")
      glBlendFunc(GLenum(GL_SRC_ALPHA), GLenum(GL_ONE_MINUS_SRC_ALPHA))
      // Set up fog
      glFogi(GLenum(GL_FOG_MODE), GL_LINEAR)
      checkGLError("initGL", "glFogi")
      glFogfv(GLenum(GL_FOG_COLOR), fogColor)
      checkGLError("initGL", "glFogfv(GL_FOG_COLOR)")
      glFogf(GLenum(GL_FOG_DENSITY), saverParams.fogDensity)
      checkGLError("initGL", "glFogf(GL_FOG_DENSITY)")
      glFogf(GLenum(GL_FOG_START), GLfloat(clipNear))
      checkGLError("initGL", "glFogf(GL_FOG_START)")
      glFogf(GLenum(GL_FOG_END), GLfloat(clipFar * 1.2))
      checkGLError("initGL", "glFogf(GL_FOG_END)")
      applyFog()
      // We use GL arrays for drawing the Matrix strips, so enable them now
      glEnableClientState(GLenum(GL_VERTEX_ARRAY))
      checkGLError("initGL", "glEnableClientState(GL_VERTEX_ARRAY)")
      glEnableClientState(GLenum(GL_COLOR_ARRAY))
      checkGLError("initGL", "glEnableClientState(GL_COLOR_ARRAY)")
      glEnableClientState(GLenum(GL_TEXTURE_COORD_ARRAY))
      checkGLError("initGL", "glEnableClientState(GL_TEXTURE_COORD_ARRAY)")
   }

   // Set up viewport and projection for the given size in pixels
   private func resizeGL(width: GLsizei, height: GLsizei) {
      glViewport(0, 0, width, height)
      checkGLError("resizeGL", "glViewport")
      glMatrixMode(GLenum(GL_PROJECTION))
      checkGLError("resizeGL", "glMatrixMode(GL_PROJECTION)")
      glLoadIdentity()
      checkGLError("resizeGL", "glLoadIdentity")
      // 45 degrees FOV = 50mm lens on a 35mm camera, should look natural
      // Store the aspect ratio for later use
      aspectRatio = Float(width) / Float(height)
      saverParams.aspectRatio = aspectRatio
      let top = clipNear * tan(fieldOfView / 2 * .pi / 180)
      let right = top * Double(aspectRatio)
      glFrustum(-right, right, -top, top, clipNear, clipFar)
      checkGLError("resizeGL", "glFrustum")
      // Go back to manipulating the model (objects)
      glMatrixMode(GLenum(GL_MODELVIEW))
      checkGLError("resizeGL", "glMatrixMode(GL_MODELVIEW)")
      glLoadIdentity()
      checkGLError("resizeGL", "glLoadIdentity")
   }

   // Draw the current frame. Called by the GL view.
   func drawGL() {
      guard let glview, let context = glview.openGLContext else { return }
      context.makeCurrentContext()
      // Initialize OpenGL if necessary
      if !didGLinit {
         didGLinit = true
         initGL()
      }
      // Follow changes of size or screen resolution, working in pixels rather than points
      let pixels = glview.convertToBacking(glview.bounds.size)
      if pixels != viewportSize && pixels.height > 0 {
         viewportSize = pixels
         context.update()
         resizeGL(width: GLsizei(pixels.width), height: GLsizei(pixels.height))
      }
      glClearColor(0.0, 0.0, 0.0, 0.0)
      checkGLError("drawGL", "glClearColor")
      glClear(GLbitfield(GL_COLOR_BUFFER_BIT))
      checkGLError("drawGL", "glClear")
      if let texture = matrixGlyphs?.glTexture {
         // Bind the texture we loaded
         if glIsTexture(texture) == 0 {
            logError("drawGL", "Someone stole our texture, call the OpenGL texture police.")
         }
         checkGLError("drawGL", "glIsTexture")
         glBindTexture(GLenum(GL_TEXTURE_2D), texture)
         checkGLError("drawGL", "glBindTexture")
         // Draw all the strips by asking them to draw themselves
         for strip in matrixStrips {
            strip.draw()
         }
      }
      context.flushBuffer()
      checkGLError("drawGL", "flushBuffer")
   }

   // MARK: - Configuration sheet handling

   override var hasConfigureSheet: Bool {
      true
   }

   override var configureSheet: NSWindow? {
      let controller = prefsWindow ?? MatrixPrefsWindow(windowNibName: "Matrix")
      prefsWindow = controller
      guard let sheet = controller.window else { return nil }
      controller.loadControls()
      return sheet
   }
}
