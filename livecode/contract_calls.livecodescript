script "ContractCalls"
-- The engine contract's calls that the owner's engine script does not have itself
-- (LIB_ig3d/ENGINE_CONTRACT.md, TODO A-93, A-96). Hand-written; not generated.
--
-- Engine 1 (pure xTalk). xt3d's tools/make_vibe_xt3d.py appends this file to the Vibecode3D
-- engine after vibe_xt3d_overrides.livecodescript, the same way: a handler here that the
-- engine also has replaces it (the engine's becomes Vibe.Orig.<name>), and every handler
-- shares the engine's script locals. So XT (the Game Player) and xRay (the xt3d bench) get
-- these from one place. The engine source in Vibecode3D is not touched.
--
-- Names are the final ones (Rename Day): no old names, no aliases.
-- Hosts may set two globals before Game.OnStart:
--   gV3DEdition   "XT" (empty means XT), "xRay", "Box2DXT", "xRayBox"
--   gV3DHas       the optional parts this host has, comma separated: physics, sound, models

------------------------------------------------------------------------- the camera

## Turns the camera, radians. Yaw: 0 looks along +Z, positive turns right. Pitch: positive
## looks up. Roll: positive tips the picture clockwise. An empty number leaves that turn alone.
on Camera.SetLook pYaw, pPitch, pRoll
   global gCameraYaw, gCameraPitch, gCameraRoll
   if pYaw is a number then put pYaw into gCameraYaw
   if pPitch is a number then put pPitch into gCameraPitch
   if pRoll is a number then put pRoll into gCameraRoll
end Camera.SetLook

## Where a world point shows: "x,y" in the same pixels Game.OnClick gets and
## Camera.ScreenToFloor takes, or empty when it is behind the camera.
function Camera.WorldToScreen pX, pY, pZ
   local tP, tS
   if pX is not a number or pY is not a number or pZ is not a number then return empty
   Render.FrameMatrices
   put Mat3.Apply(sCamM, pX, pY, pZ) into tP
   put ProjectVertex((word 1 of tP) + (word 1 of sFrameT), \
         (word 2 of tP) + (word 2 of sFrameT), \
         (word 3 of tP) + (word 3 of sFrameT)) into tS
   if tS is empty then return empty
   return (word 1 of tS) & comma & (word 2 of tS)
end Camera.WorldToScreen

## REPLACES the engine's: the camera turn with roll after pitch and yaw.
## Roll 0 (every game today) gives exactly the engine's own matrix.
function Mat3.Camera
   global gCameraRoll
   local tC, tS
   if gCameraRoll is not a number or gCameraRoll = 0 then return Vibe.Orig.Mat3.Camera()
   put cos(gCameraRoll) into tC
   put sin(gCameraRoll) into tS
   return Mat3.Mul(tC & comma & -tS & comma & 0 & comma & tS & comma & tC & comma & 0 & ",0,0,1", \
         Vibe.Orig.Mat3.Camera())
end Mat3.Camera

## REPLACES the engine's: Camera.Reset (its alias) also levels the roll.
on Engine.ResetCamera
   global gCameraRoll
   Vibe.Orig.Engine.ResetCamera
   put 0 into gCameraRoll
end Engine.ResetCamera

## REPLACES the engine's: a new game starts with no roll.
on init.globals
   global gCameraRoll
   Vibe.Orig.init.globals
   put 0 into gCameraRoll
end init.globals

------------------------------------------------------------------------- objects

## The ids of the living objects, one a line; with a mesh name, only those drawn with it.
function Scene.Objects pMesh
   global gSceneObjects
   local tOut, tEntry
   repeat for each line tEntry in gSceneObjects
      if pMesh is empty or word 1 of tEntry is pMesh then put word 2 of tEntry & cr after tOut
   end repeat
   delete the last char of tOut
   return tOut
end Scene.Objects

## The ids of the objects under a screen point, one a line, the one most likely meant first; empty:
## none there.
## Pixels as Game.OnClick gets them. Under the point: inside the object's outline, or within 6
## pixels of one of its lines. Only what is drawn counts: not behind the camera, not hidden.
## The order: in steps of three times the size (the mesh's radius) the small before the big, so a thing
## in a maze, in a canyon or on a floor is before what is round or below it; of about one size, the nearest.
function Scene.ObjectsAt pX, pY
   global gSceneObjects
   local tEntry, tId, tMesh, tXf, tBuf, tDX, tDY, tLen, tAlong, tOff, tFar, tOut, tLeast, tSize
   if pX is not a number or pY is not a number then return empty
   Render.BeginFrame
   put (pX - sProjOffX) / sProjK into tDX
   put (pY - sProjOffY) / sProjK into tDY
   put tDX ^ 2 + tDY ^ 2 + 1 into tLen
   repeat for each line tEntry in gSceneObjects
      put word 2 of tEntry into tId
      put Mesh.Get(word 1 of tEntry) into tMesh
      if tMesh["count"] is not a number or tMesh["count"] < 1 then next repeat
      set the itemDelimiter to comma
      put Xform.Object(tId) into tXf
      put tMesh["radius"] + 0 into tSize
      -- the ball around it, first: most objects are nowhere near (a mesh that does not know its size is looked at)
      put max(0, (item 10 of tXf * tDX + item 11 of tXf * tDY + item 12 of tXf) / tLen) into tAlong
      put sqrt((item 10 of tXf - tAlong * tDX) ^ 2 + (item 11 of tXf - tAlong * tDY) ^ 2 + (item 12 of tXf - tAlong) ^ 2) into tOff
      if tSize > 0 and tOff > tSize * 1.01 + 8 * max(gNearPlane, tAlong) / sProjK then next repeat
      if Entity.ShownGraphic(tId, "visible") is false then next repeat
      put empty into tBuf
      RenderMeshInto word 1 of tEntry, tId, "_", tBuf, true
      if tBuf["_"] is empty then next repeat
      if not Pick.OnLine(tBuf["_"], pX, pY, 6) and not Pick.Inside(tMesh, tXf, tDX, tDY) then next repeat
      put Pick.Depth(tMesh, tXf, tDX, tDY) into tFar
      if tFar is empty then put tAlong into tFar
      put max(0.001, tSize) into tSize
      put tFar && tId && tSize & cr after tOut
      if tLeast is empty or tSize < tLeast then put tSize into tLeast
   end repeat
   sort lines of tOut numeric by word 1 of each
   sort lines of tOut numeric by trunc(ln(word 3 of each / tLeast) / ln(3) + 0.000001)      -- keeps the order of equals
   put empty into tBuf
   repeat for each line tEntry in tOut
      put word 2 of tEntry & cr after tBuf
   end repeat
   delete the last char of tBuf
   return tBuf
end Scene.ObjectsAt

-- is the point within pNear pixels of one of these lines (a graphic's points; a blank line lifts the pen)?
function Pick.OnLine pPoints, pX, pY, pNear
   local tLine, x, y, tWasX, tWasY, tHas, t, tL
   put false into tHas
   set the itemDelimiter to comma
   repeat for each line tLine in pPoints
      if tLine is empty then
         put false into tHas
         next repeat
      end if
      put item 1 of tLine - pX into x
      put item 2 of tLine - pY into y
      if tHas then
         put (x - tWasX) ^ 2 + (y - tWasY) ^ 2 into tL
         put 0 into t
         if tL > 0 then put max(0, min(1, -(tWasX * (x - tWasX) + tWasY * (y - tWasY)) / tL)) into t
         if (tWasX + t * (x - tWasX)) ^ 2 + (tWasY + t * (y - tWasY)) ^ 2 <= pNear ^ 2 then return true
      end if
      put x into tWasX
      put y into tWasY
      put true into tHas
   end repeat
   return false
end Pick.OnLine

-- does the line of sight (pDX, pDY, 1; camera space) go through the mesh's outline? Seen along it the corners then lie all
-- around, with no gap of half a turn. From the mesh itself: the drawn lines are cut off at the window's edge
function Pick.Inside pMesh, pXf, pDX, pDY
   local i, x, y, z, tX, tY, tZ, tA, tB, tClip, tAngles, tFirst, tLast, tGap
   set the itemDelimiter to comma
   repeat with i = 1 to pMesh["count"]
      put pMesh["vx"][i] into x
      put pMesh["vy"][i] into y
      put pMesh["vz"][i] into z
      put item 1 of pXf * x + item 2 of pXf * y + item 3 of pXf * z + item 10 of pXf into tX[i]
      put item 4 of pXf * x + item 5 of pXf * y + item 6 of pXf * z + item 11 of pXf into tY[i]
      put item 7 of pXf * x + item 8 of pXf * y + item 9 of pXf * z + item 12 of pXf into tZ[i]
   end repeat
   repeat with i = 1 to pMesh["edgeCount"]
      put pMesh["ea"][i] into tA
      put pMesh["eb"][i] into tB
      if tZ[tA] < gNearPlane and tZ[tB] < gNearPlane then next repeat
      if tZ[tA] >= gNearPlane and tZ[tB] >= gNearPlane then
         put atan2(tY[tA] / tZ[tA] - pDY, tX[tA] / tZ[tA] - pDX) & cr & atan2(tY[tB] / tZ[tB] - pDY, tX[tB] / tZ[tB] - pDX) & cr after tAngles
      else
         put ClipLineToNearPlane(tX[tA], tY[tA], tZ[tA], tX[tB], tY[tB], tZ[tB]) into tClip
         if tClip is empty then next repeat
         put atan2(word 2 of tClip / word 3 of tClip - pDY, word 1 of tClip / word 3 of tClip - pDX) & cr & \
               atan2(word 5 of tClip / word 6 of tClip - pDY, word 4 of tClip / word 6 of tClip - pDX) & cr after tAngles
      end if
   end repeat
   if tAngles is empty then return false
   sort lines of tAngles numeric
   put line 1 of tAngles into tFirst
   put tFirst into tLast
   put 0 into tGap
   repeat for each line tA in tAngles
      put max(tGap, tA - tLast) into tGap
      put tA into tLast
   end repeat
   put max(tGap, tFirst + 2 * pi - tLast) into tGap
   return tGap < pi
end Pick.Inside

-- how far along the line of sight (pDX, pDY, 1; camera space) it meets the mesh's own box: where it
-- goes in, or, from inside the box, where it comes out. empty: it passes the box by
function Pick.Depth pMesh, pXf, pDX, pDY
   local i, tAxis, tV, tLo, tHi, tFrom, tDir, tIn, tOut, tA, tB
   set the itemDelimiter to comma
   repeat for each item tAxis in "1,2,3"
      put pMesh["v" & char tAxis of "xyz"] into tV
      put tV[1] into tLo
      put tV[1] into tHi
      repeat with i = 2 to pMesh["count"]
         if tV[i] < tLo then put tV[i] into tLo
         if tV[i] > tHi then put tV[i] into tHi
      end repeat
      -- the camera and the line of sight in the mesh's own space (the turn's transpose)
      put -(item tAxis of pXf * item 10 of pXf + item (tAxis + 3) of pXf * item 11 of pXf + item (tAxis + 6) of pXf * item 12 of pXf) into tFrom
      put item tAxis of pXf * pDX + item (tAxis + 3) of pXf * pDY + item (tAxis + 6) of pXf into tDir
      if abs(tDir) < 0.0000001 then
         if tFrom < tLo or tFrom > tHi then return empty
         next repeat
      end if
      put (tLo - tFrom) / tDir into tA
      put (tHi - tFrom) / tDir into tB
      if tIn is empty or min(tA, tB) > tIn then put min(tA, tB) into tIn
      if tOut is empty or max(tA, tB) < tOut then put max(tA, tB) into tOut
   end repeat
   if tIn is empty or tIn > tOut or tOut < 0 then return empty
   if tIn < 0 then return tOut
   return tIn
end Pick.Depth

## Draws the object with another mesh from now on. Its radius becomes the new mesh's
## (Entity.Set pId, "radius" afterwards to keep another). the result: empty, or why not.
on Entity.SetMesh pId, pMesh
   global gSceneObjects, gObjectTransforms
   local tOut, tEntry, tFound, tMesh
   if not Mesh.Has(pMesh) then return "Entity.SetMesh: no mesh" && pMesh
   put false into tFound
   repeat for each line tEntry in gSceneObjects
      if word 2 of tEntry is pId and pId is not empty then
         put pMesh into word 1 of tEntry
         put true into tFound
      end if
      put tEntry & cr after tOut
   end repeat
   if not tFound then return "Entity.SetMesh: no object" && pId
   delete the last char of tOut
   put tOut into gSceneObjects
   put pMesh into gObjectTransforms[pId]["mesh"]
   put Mesh.Get(pMesh) into tMesh
   if tMesh["radius"] is a number then put tMesh["radius"] into gObjectTransforms[pId]["radius"]
   return empty
end Entity.SetMesh

## Draws the object in another colour from now on: a name, #RRGGBB or r,g,b, as for
## Entity.Spawn. Objects of one colour share one graphic ("Batch_<colour>"), so this moves the
## object to the new colour's graphic; the old one is cleared by the next frame if it is left
## empty. Nothing else about the object changes. the result: empty, or why not.
on Entity.SetColor pId, pColor
   global gSceneObjects, gObjectTransforms
   local tOut, tEntry, tFound, tGraphic
   if pColor is empty then return "Entity.SetColor: no colour"
   put Scene.ColorGraphic(pColor) into tGraphic
   put false into tFound
   repeat for each line tEntry in gSceneObjects
      if word 2 of tEntry is pId and pId is not empty then
         -- an object with a graphic of its own (word 3 empty): clear it, it is not drawn again
         if word 3 of tEntry is empty and there is a graphic pId then set the points of graphic pId to empty
         put word 1 to 2 of tEntry && tGraphic into tEntry
         put true into tFound
      end if
      put tEntry & cr after tOut
   end repeat
   if not tFound then return "Entity.SetColor: no object" && pId
   delete the last char of tOut
   put tOut into gSceneObjects
   put pColor into gObjectTransforms[pId]["color"]
   return empty
end Entity.SetColor

## Sets a value the engine understands: hp (hits it takes before it explodes), ttl (steps
## until the engine removes it), radius (units, for collisions). Empty clears hp or ttl.
## the result: empty, or why not.
on Entity.Set pId, pProp, pValue
   global gObjectTransforms
   if not Scene.Has(pId) then return "Entity.Set: no object" && pId
   if pProp is not among the items of "hp,ttl,radius" then return "Entity.Set: not a property:" && pProp & " (hp, ttl, radius)"
   if pValue is empty and pProp is not "radius" then
      delete variable gObjectTransforms[pId][pProp]
      return empty
   end if
   if pValue is not a number then return "Entity.Set:" && pProp && "takes a number"
   put pValue into gObjectTransforms[pId][pProp]
   return empty
end Entity.Set

## Reads one back: hp, ttl, radius, mesh, group, color. Empty when the object is gone.
## color is as the game wrote it (Entity.Spawn or Entity.SetColor).
function Entity.Get pId, pProp
   global gObjectTransforms, gSceneObjects
   local tEntry, tGraphic
   if not Scene.Has(pId) then return empty
   if pProp is not among the items of "hp,ttl,radius,mesh,group,color" then return empty
   if pProp is "color" and gObjectTransforms[pId]["color"] is empty then
      -- never recoloured: the colour it was spawned with, kept by its graphic
      repeat for each line tEntry in gSceneObjects
         if word 2 of tEntry is pId then
            put word 3 of tEntry into tGraphic
            if tGraphic is empty then put pId into tGraphic
            return sOrigColor[tGraphic]
         end if
      end repeat
   end if
   return gObjectTransforms[pId][pProp]
end Entity.Get

------------------------------------------------------------------------- effects (18 Dec 2026)
-- LiveCode's own graphic effects on what the game draws, set by a script, the console or the Entity Editor (LIB_EDITOR):
-- the same calls for all three. Kept in the global gEntityFx[who][effect] as one line of text ("color=own;blendMode=normal;
-- ..."); gEntityFxN counts the changes, so a host knows when to look again. XT draws them; xRay only remembers them
-- (raylib draws there, not LiveCode).

## Gives an object, a kind of object or everything an effect.
##   pWho       an object's id; "kind:Rock" (every object drawn with the mesh Rock); "all" (every object);
##              "words", "shots" or "particles" (the HUD's letters, the laser, the sparks)
##   pEffect    outerGlow, innerGlow, colorOverlay, innerShadow, dropShadow, blendLevel
##   pSettings  "size=8;color=255,0,0": what is not named gets its standard; or an array of them; "on" (all
##              standard); "off"; empty: not set here any more, so its kind's or everyone's counts.
##              keys: color (r,g,b, a name, #RRGGBB, "own" = the line's own, "half" = that at half light), blendMode
##              (normal, multiply, colorDodge), opacity 0..255, filter (gaussian, box1pass, box2pass, box3pass),
##              size, spread 0..255, distance, angle 0..360; blendLevel takes a number, 0..100
## An object's own effect wins over its kind's, the kind's over everyone's. the result: empty, or why not.
on Entity.SetEffect pWho, pEffect, pSettings
   global gEntityFx, gEntityFxN
   local tWho, tName, tText
   put Effect.Who(pWho) into tWho
   if tWho is empty then return "Entity.SetEffect: no object" && pWho
   put Effect.Name(pEffect) into tName
   if tName is empty then return "Entity.SetEffect: not an effect:" && pEffect & " (" & Effect.Names() & ")"
   put Effect.Text(tName, pSettings) into tText
   if tText begins with "error " then return "Entity.SetEffect:" && word 2 to -1 of tText
   if tText is gEntityFx[tWho][tName] then return empty
   if tText is empty then
      delete variable gEntityFx[tWho][tName]
      if the keys of gEntityFx[tWho] is empty then
         delete variable gEntityFx[tWho]
      end if
   else
      put tText into gEntityFx[tWho][tName]
   end if
   add 1 to gEntityFxN
   return empty
end Entity.SetEffect

## The effect set for exactly this one, as Entity.SetEffect takes it: "off", settings, or empty (not set here).
function Entity.GetEffect pWho, pEffect
   global gEntityFx
   return gEntityFx[Effect.Who(pWho)][Effect.Name(pEffect)]
end Entity.GetEffect

## The effect that counts for this one: its own, else its kind's, else everyone's; empty when it has none.
function Entity.ShownEffect pWho, pEffect
   global gEntityFx
   local tWho, tName, tText, tId
   put Effect.Name(pEffect) into tName
   put Effect.Who(pWho) into tWho
   if tWho is empty or tName is empty then return empty
   put gEntityFx[tWho][tName] into tText
   if tText is empty and tWho begins with "object:" then
      put char 8 to -1 of tWho into tId
      put gEntityFx["kind:" & Entity.Get(tId, "mesh")][tName] into tText
   end if
   if tText is empty and (tWho begins with "object:" or tWho begins with "kind:") then put gEntityFx["all"][tName] into tText
   if tText is "off" then return empty
   return tText
end Entity.ShownEffect

## Takes every effect off this one (so its kind's or everyone's counts); empty: off everything there is.
on Entity.ClearEffects pWho
   global gEntityFx, gEntityFxN
   local tWho
   put Effect.Who(pWho) into tWho
   if pWho is empty then
      put empty into gEntityFx
   else
      delete variable gEntityFx[tWho]
   end if
   add 1 to gEntityFxN
end Entity.ClearEffects

-- helpers of the four calls above, shared with the host that draws and with the Entity Editor
function Effect.Names
   return "outerGlow,innerGlow,colorOverlay,innerShadow,dropShadow,blendLevel"
end Effect.Names

-- as it is written here, whatever the case; empty: there is none of that name
function Effect.Name pEffect
   local tName
   set the itemDelimiter to comma
   repeat for each item tName in Effect.Names()
      if tName is pEffect then return tName
   end repeat
   return empty
end Effect.Name

-- "all", "words", "shots", "particles", "kind:<mesh>" or "object:<id>"; a bare id must be a living object
-- ("object:<id>" need not be: saved effects are there before the game makes its objects)
function Effect.Who pWho
   if pWho is empty then return empty
   if Scene.Has(pWho) then return "object:" & pWho
   if pWho is among the items of "all,words,shots,particles" then return toLower(pWho)
   if pWho begins with "kind:" and the number of chars of pWho > 5 then return "kind:" & char 6 to -1 of pWho
   if pWho begins with "object:" and the number of chars of pWho > 7 then return "object:" & char 8 to -1 of pWho
   return empty
end Effect.Who

-- the settings an effect has, with their standards, in the order they are kept
function Effect.Standard pEffect
   switch pEffect
      case "outerGlow"
         return "color=own;blendMode=normal;opacity=255;filter=gaussian;size=6;spread=0"
      case "innerGlow"
         return "color=255,255,255;blendMode=normal;opacity=128;filter=gaussian;size=3;spread=0"
      case "colorOverlay"
         return "color=255,255,255;blendMode=normal;opacity=255"
      case "innerShadow"
         return "color=0,0,0;blendMode=normal;opacity=191;filter=gaussian;size=3;spread=0;distance=3;angle=45"
      case "dropShadow"
         -- half the line's own light: a black shadow would not show on a black background
         return "color=half;blendMode=normal;opacity=191;filter=gaussian;size=3;spread=0;distance=8;angle=45"
      case "blendLevel"
         return "level=50"
   end switch
   return empty
end Effect.Standard

-- "key=value;key=value" as an array
function Effect.Array pText
   local tA
   split pText by ";" and "="
   put pText into tA
   return tA
end Effect.Array

-- settings (text or array) whole and in order; "off"; empty; "error <why>"
function Effect.Text pEffect, pSettings
   local tA, tS, tKey, tOut, tV, tPart, tHave
   if pSettings is an array then
      put pSettings into tS
   else
      put word 1 to -1 of pSettings into pSettings
      if pSettings is empty or pSettings is "off" then return toLower(pSettings)
      if pEffect is "blendLevel" and pSettings is a number then put "level=" & pSettings into pSettings
      if pSettings is not "on" then
         put Effect.Array(pSettings) into tS
      end if
   end if
   put Effect.Array(Effect.Standard(pEffect)) into tA
   repeat for each key tKey in tS
      -- what LiveCode itself adds to an effect's array is let by
      if word 1 of tKey is among the items of "range,source,knockout" then next repeat
      put word 1 of tKey into tPart
      if tPart is not among the keys of tA then return "error" && pEffect && "has no setting" && quote & tPart & quote
      put Effect.Value(tPart, word 1 to -1 of tS[tKey]) into tV
      if tV is empty then return "error" && pEffect && tPart && "can't be" && quote & tS[tKey] & quote
      put tV into tHave[tPart]
   end repeat
   set the itemDelimiter to ";"
   repeat for each item tPart in Effect.Standard(pEffect)
      put char 1 to (offset("=", tPart) - 1) of tPart into tKey
      put tHave[tKey] into tV
      if tV is empty then put tA[tKey] into tV
      put tKey & "=" & tV & ";" after tOut
   end repeat
   return char 1 to -2 of tOut
end Effect.Text

-- one setting's value, put right (numbers whole and in range); empty: it can't be that
function Effect.Value pKey, pValue
   local tName, tN
   set the itemDelimiter to comma
   switch pKey
      case "color"
         if pValue is "own" or pValue is "half" then return toLower(pValue)
         if pValue is among the items of "white,black,red,green,blue,yellow,orange,cyan,magenta,purple,gray,grey" then return Color.ToRGB(pValue)
         if char 1 of pValue is "#" and the number of chars of pValue is 7 then put Color.ToRGB(pValue) into pValue
         if the number of items of pValue is not 3 then return empty
         repeat with tN = 1 to 3
            if word 1 of item tN of pValue is not a number then return empty
            put max(0, min(255, round(word 1 of item tN of pValue))) into item tN of pValue
         end repeat
         return pValue
      case "blendMode"
         -- the only three LiveCode takes on a graphic's effect (any other name quietly becomes normal)
         repeat for each item tName in "normal,multiply,colorDodge"
            if tName is pValue then return tName
         end repeat
         return empty
      case "filter"
         repeat for each item tName in "gaussian,box1pass,box2pass,box3pass"
            if tName is pValue then return tName
         end repeat
         return empty
   end switch
   if pValue is not a number then return empty
   if pKey is "level" then return max(0, min(100, round(pValue)))
   if pKey is "angle" then return ((round(pValue) mod 360) + 360) mod 360
   return max(0, min(255, round(pValue)))
end Effect.Value

------------------------------------------------------------------------- the drawn graphic's properties (18 Dec 2026)
-- What a line graphic has in xTalk (its label, lineSize, dashes, arrows, markers ...), for what the game draws: the same calls
-- for a script, the console and the Entity Editor's Object tab. Kept in the global gEntityGfx[who][property]; gEntityFxN counts
-- these changes too. XT draws them; xRay only remembers them.

## Sets a property of the graphic an object, a kind of object or everything is drawn with.
##   pWho     as for Entity.SetEffect: an id, "kind:Rock", "all", "words", "shots", "particles"
##   pProp    label (text) | opaque, visible, disabled, showName, antialiased, startArrow, endArrow, markerDrawn, markerFilled
##            (true / false) | lineSize, markerLineSize (0..100) | dashes ("8,4": drawn, not drawn; "none")
##            markerSize (2..200: how wide, in pixels) | markerShape: square, diamond, triangle, circle, cross, or points of your own,
##            "-1,0 0,-1 1,0" (0,0 is the corner it marks; "/" lifts the pen, xTalk closes
##            each stroke; any scale, markerSize says how wide)
##   pValue   empty: not set here any more, so its kind's or everyone's counts
## An object's own wins over its kind's, the kind's over everyone's. name and points can be read (Entity.ShownGraphic gives the
## name), not set: the game makes them. visible false only hides it: it still moves and is still hit.
## the result: empty, or why not.
on Entity.SetGraphic pWho, pProp, pValue
   global gEntityGfx, gEntityFxN
   local tWho, tName, tV
   put Effect.Who(pWho) into tWho
   if tWho is empty then return "Entity.SetGraphic: no object" && pWho
   if pProp is among the items of "name,points" then return "Entity.SetGraphic:" && pProp && "is made by the game, it can't be set"
   put Graphic.Name(pProp) into tName
   if tName is empty then return "Entity.SetGraphic: not a property:" && pProp & " (" & Graphic.Names() & ")"
   if pValue is not empty then
      if tName is "opaque" and tWho is among the items of "words,shots,particles" then return "Entity.SetGraphic: opaque is for objects"
      put Graphic.Value(tName, pValue) into tV
      if tV is empty then return "Entity.SetGraphic:" && tName && "can't be" && quote & pValue & quote
   end if
   -- "1" and "true" never meet here, but a label may change only its capitals
   set the caseSensitive to true
   if (tV & "|") is (gEntityGfx[tWho][tName] & "|") then return empty
   set the caseSensitive to false
   if tV is empty then
      delete variable gEntityGfx[tWho][tName]
      if the keys of gEntityGfx[tWho] is empty then
         delete variable gEntityGfx[tWho]
      end if
   else
      put tV into gEntityGfx[tWho][tName]
   end if
   add 1 to gEntityFxN
   return empty
end Entity.SetGraphic

## What is set for exactly this one; empty: nothing here.
function Entity.GetGraphic pWho, pProp
   global gEntityGfx
   return gEntityGfx[Effect.Who(pWho)][Graphic.Name(pProp)]
end Entity.GetGraphic

## What counts for this one: its own, else its kind's, else everyone's, else the standard. "name": its id, or its kind.
function Entity.ShownGraphic pWho, pProp
   local tWho, tV
   put Effect.Who(pWho) into tWho
   if pProp is "name" then
      if tWho begins with "object:" then return char 8 to -1 of tWho
      if tWho begins with "kind:" then return char 6 to -1 of tWho
      return tWho
   end if
   put Graphic.Set(tWho, Graphic.Name(pProp)) into tV
   if tV is empty then return Graphic.Standard(Graphic.Name(pProp))
   return tV
end Entity.ShownGraphic

## Takes every property off this one (so its kind's or everyone's count); empty: off everything there is.
on Entity.ClearGraphic pWho
   global gEntityGfx, gEntityFxN
   local tWho
   if pWho is empty then
      put empty into gEntityGfx
   else
      put Effect.Who(pWho) into tWho
      delete variable gEntityGfx[tWho]
   end if
   add 1 to gEntityFxN
end Entity.ClearGraphic

-- helpers of the four calls above, shared with the host that draws and with the Entity Editor
function Graphic.Names
   return "label,opaque,visible,disabled,showName,antialiased,lineSize,dashes,startArrow,endArrow,markerDrawn,markerLineSize,markerFilled,markerSize,markerShape"
end Graphic.Names

function Graphic.Name pProp
   local tName
   set the itemDelimiter to comma
   repeat for each item tName in Graphic.Names()
      if tName is pProp then return tName
   end repeat
   return empty
end Graphic.Name

function Graphic.Standard pProp
   switch pProp
      case "label"
         return empty
      case "visible"
      case "antialiased"
         return true
      case "lineSize"
      case "markerLineSize"
         return 1
      case "dashes"
         return "none"
      case "markerSize"
         return 4
      case "markerShape"
         return "square"
   end switch
   return false
end Graphic.Standard

-- a markerShape (a name or points) at a size, as the points of one marker (xTalk's markerPoints)
function Graphic.Marker pShape, pSize
   local tOne, tMost, tOut, tX, tY, tLow
   switch pShape
      case "square"
         put "-1,-1 1,-1 1,1 -1,1 -1,-1" into pShape
         break
      case "diamond"
         put "0,-1 1,0 0,1 -1,0 0,-1" into pShape
         break
      case "triangle"
         put "0,-1 1,1 -1,1 0,-1" into pShape
         break
      case "circle"
         put "0,-1 .5,-.87 .87,-.5 1,0 .87,.5 .5,.87 0,1 -.5,.87 -.87,.5 -1,0 -.87,-.5 -.5,-.87 0,-1" into pShape
         break
      case "cross"
         put "-1,0 1,0 / 0,-1 0,1" into pShape
         break
   end switch
   set the itemDelimiter to comma
   put 0 into tMost
   repeat for each word tOne in pShape
      if tOne is "/" then next repeat
      put max(tMost, abs(item 1 of tOne), abs(item 2 of tOne)) into tMost
   end repeat
   if tMost is 0 then return empty
   put pSize div 2 into tLow
   repeat for each word tOne in pShape
      if tOne is "/" then
         put return after tOut
         next repeat
      end if
      put round((item 1 of tOne / tMost + 1) / 2 * pSize) - tLow into tX
      put round((item 2 of tOne / tMost + 1) / 2 * pSize) - tLow into tY
      put tX & comma & tY & return after tOut
   end repeat
   return char 1 to -2 of tOut
end Graphic.Marker

-- a value put right; empty: it can't be that
function Graphic.Value pProp, pValue
   local tOne, tOut, tSum
   if pProp is "markerShape" then
      put word 1 to -1 of pValue into pValue
      if pValue is among the items of "square,diamond,triangle,circle,cross" then return toLower(pValue)
      -- points: a line each (a blank line lifts the pen), or with spaces between
      replace return & return with " / " in pValue
      replace ";" with space in pValue
      set the itemDelimiter to comma
      repeat for each word tOne in pValue
         if tOne is "/" then
            put "/ " after tOut
            next repeat
         end if
         if the number of items of tOne is not 2 or item 1 of tOne is not a number or item 2 of tOne is not a number then return empty
         put (item 1 of tOne + 0) & comma & (item 2 of tOne + 0) & space after tOut
      end repeat
      put word 1 to -1 of tOut into tOut
      -- at least a line, and no more than a marker needs: every one of them is drawn at every corner
      if the number of words of tOut < 2 or the number of words of tOut > 64 or Graphic.Marker(tOut, 10) is empty then return empty
      return tOut
   end if
   if pProp is "label" then
      -- one line, and no quote: a script line can hold it
      replace return with space in pValue
      replace quote with "'" in pValue
      return word 1 to -1 of pValue
   end if
   put word 1 to -1 of pValue into pValue
   if pProp is "dashes" then
      if pValue is "none" then return "none"
      set the itemDelimiter to comma
      if the number of items of pValue > 2 then return empty
      put 0 into tSum
      repeat for each item tOne in pValue
         if tOne is not a number then return empty
         put max(0, min(255, round(tOne))) into tOne
         add tOne to tSum
         put tOne & comma after tOut
      end repeat
      if tSum is 0 then return "none"
      return char 1 to -2 of tOut
   end if
   if pProp is "lineSize" or pProp is "markerLineSize" then
      if pValue is not a number then return empty
      return max(0, min(100, round(pValue)))
   end if
   if pProp is "markerSize" then
      if pValue is not a number then return empty
      return max(2, min(200, round(pValue)))
   end if
   if pValue is among the items of "true,on,yes,1" then return true
   if pValue is among the items of "false,off,no,0" then return false
   return empty
end Graphic.Value

-- what is set for this one, its kind or everyone; empty: nothing. pWho as Effect.Who gives it
function Graphic.Set pWho, pProp
   global gEntityGfx
   local tV
   if pWho is empty or pProp is empty then return empty
   put gEntityGfx[pWho][pProp] into tV
   if tV is empty and pWho begins with "object:" then put gEntityGfx["kind:" & Entity.Get(char 8 to -1 of pWho, "mesh")][pProp] into tV
   if tV is empty and (pWho begins with "object:" or pWho begins with "kind:") then put gEntityGfx["all"][pProp] into tV
   return tV
end Graphic.Set

-- all that is not standard as one text for the host that draws: "lineSize:3|dashes:8,4"; "hidden"; empty: nothing.
-- The label is in hex (it may hold any character). "solo:true": this one needs a graphic of its own (a name, an arrow, a filling
-- belong to one object, not to all that share its colour). pAlways true: never "hidden" (the Entity Editor's preview)
function Graphic.Sig pWho, pAlways
   global gEntityGfx
   local tName, tV, tOut, tSolo, tNamed
   if the keys of gEntityGfx is empty then return empty
   if pAlways is not true and Graphic.Set(pWho, "visible") is false then return "hidden"
   put (Graphic.Set(pWho, "showName") is true) into tNamed
   put tNamed into tSolo
   set the itemDelimiter to comma
   repeat for each item tName in Graphic.Names()
      if tName is "visible" then next repeat
      put Graphic.Set(pWho, tName) into tV
      if tV is empty then next repeat
      if tName is "label" then
         if not tNamed then next repeat
         get binaryDecode("H*", textEncode(tV, "UTF-8"), tV)
      else if tName is not "antialiased" and tV is Graphic.Standard(tName) then
         next repeat      -- the host has a standard of its own for antialiased only
      end if
      if tName is among the items of "opaque,startArrow,endArrow" then put true into tSolo
      put tName & ":" & tV & "|" after tOut
   end repeat
   if tSolo then put "solo:true|" after tOut
   if tOut is empty then return empty
   return char 1 to -2 of tOut
end Graphic.Sig

------------------------------------------------------------------------- meshes

## True when a mesh of that name is defined (Mesh.Define, or one of the stack's own meshes).
function Mesh.Has pName
   global gMeshCache
   local tKeys, tErr
   if pName is empty then return false
   if gMeshCache[pName]["count"] is a number then return true
   try
      put the customKeys of stack (the mainStack of this stack) into tKeys
   catch tErr
      return false
   end try
   return ("xyz" & pName & "Array") is among the lines of tKeys
end Mesh.Has

------------------------------------------------------------------------- the engine

## REPLACES the engine's: adds "edition" (XT, xRay, Box2DXT, xRayBox).
function Engine.Info pKey
   global gV3DEdition
   if pKey is "edition" then
      if gV3DEdition is empty then return "XT"
      return gV3DEdition
   end if
   return Vibe.Orig.Engine.Info(pKey)
end Engine.Info

## True when this edition has an optional part: physics, sound, models. The host says
## which (gV3DHas); none does yet, so every game plays on without them.
function Engine.Has pFeature
   global gV3DHas
   if pFeature is empty then return false
   return pFeature is among the items of gV3DHas
end Engine.Has

## "x,y,down": the mouse in the same pixels Game.OnClick gets, and true while its button
## is held. Empty while an AI tests (gNoMouse).
function Engine.Mouse
   global gNoMouse
   local tLoc
   if gNoMouse is true then return empty
   put the mouseLoc into tLoc
   if tLoc is empty then return empty
   return tLoc & comma & (the mouse is down)
end Engine.Mouse

## The full path of one of the game's files, or empty. pPath is written from the projects
## folder ("LIB_GAMES/Vibecode3D_Games/Antack/antack_data.txt"). Looks in the game's own
## folder (the player's uScriptFile), then "Vibecode3D Common" beside it, then upward from
## the game's stack and from this engine, then the projects folder on WSL unless bNoWSL
## (LIB_PUBLIC/install/LAYOUT.md 5.1). The games' own copies (Face.FindFile ...) do the same.
function Game.FindFile pPath
   global bNoWSL
   local tShort, tDir, tTry, tErr, tStart
   if pPath is empty then return empty
   put pPath into tShort
   if tShort begins with "LIB_GAMES/Vibecode3D_Games/" then delete char 1 to 27 of tShort
   set the itemDel to "/"
   put empty into tDir
   try
      put the uScriptFile of this stack into tDir
   catch tErr
      put empty into tDir
   end try
   replace "\" with "/" in tDir
   if tDir contains "/" then
      delete item -1 of tDir
      put tDir & "/" & tShort into tTry
      if there is a file tTry then return tTry
      put item 1 to -2 of tDir & "/Vibecode3D Common/" into tTry
      if there is a file (tTry & pPath) then return tTry & pPath
      if there is a file (tTry & tShort) then return tTry & tShort
   end if
   repeat with tStart = 1 to 2
      if tStart is 1 then
         put the effective filename of this stack into tDir
      else
         put the effective filename of me into tDir
      end if
      replace "\" with "/" in tDir
      repeat 6 times
         delete item -1 of tDir
         if tDir is empty then exit repeat
         put tDir & "/" & pPath into tTry
         if there is a file tTry then return tTry
      end repeat
   end repeat
   if bNoWSL is true then return empty
   put "//wsl$/Ubuntu/home/igame3d/projects/" & pPath into tTry
   if there is a file tTry then return tTry
   put "/home/igame3d/projects/" & pPath into tTry
   if there is a file tTry then return tTry
   return empty
end Game.FindFile
