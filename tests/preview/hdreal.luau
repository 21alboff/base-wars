return function(store)
local function cf(...) return CFrame.new(...) end
local i1 = Instance.new("Model")
i1.Name = "Kingdom_Barracks_Interior"
local i2 = Instance.new("Part")
i2.Name = "Origin"
i2.Size = Vector3.new(0.2,0.2,0.2)
i2.CFrame = cf(0,0,0,1,0,0,0,1,0,0,0,1)
i2:SetAttribute("__mesh", false)
i2.Parent = i1
local i3 = Instance.new("Model")
i3.Name = "Bunk_L"
i3.WorldPivot = cf(-9.302549,1.9357795,-4.5952616,-0.00000004371139,0,1,0,1,0,-1,0,-0.00000004371139)
-- ScaleFactor Bunk_L 1.5197092
local i4 = Instance.new("Model")
i4.Name = "body"
i4.WorldPivot = cf(-9.302549,1.9357795,-4.5952616,-0.000000013909066,0,0.99999976,0,1,0,-1,0,-0.000000073513704)
-- ScaleFactor body 1.5197092
local i5 = Instance.new("Part")
i5.Name = "body_geom"
i5.Size = Vector3.new(3.799273,3.2632256,2.800001)
i5.CFrame = cf(-9.299999,1.9316127,-4.6003633,-0.000000013909066,0,0.99999976,0,1,0,-1,0,-0.000000073513704)
i5:SetAttribute("__mesh", true)
i5.Parent = i4
i4.Parent = i3
i3.Parent = i1
local i6 = Instance.new("Model")
i6.Name = "Hearth"
i6.WorldPivot = cf(-0.0051140925,2.5841799,5.153927,1,0,0,0,1,0,0,0,1)
-- ScaleFactor Hearth 1.7733337
local i7 = Instance.new("Model")
i7.Name = "body"
i7.WorldPivot = cf(-0.0051140925,2.5841799,5.153927,1,0,0.000000029802322,0,1,0,0.000000029802322,0,0.99999976)
-- ScaleFactor body 1.7733337
local i8 = Instance.new("Part")
i8.Name = "body_geom"
i8.Size = Vector3.new(3.0549998,4.5620146,2.6600008)
i8.CFrame = cf(0.000000044237822,2.5810072,5.17,1,0,0.000000029802322,0,1,0,0.000000029802322,0,0.99999976)
i8:SetAttribute("__mesh", true)
i8.Parent = i7
i7.Parent = i6
local i9 = Instance.new("Part")
i9.Name = "FirePoint"
i9.Size = Vector3.new(0.4,0.4,0.4)
i9.CFrame = cf(0,1.3036432,5.037,1,0,0,0,1,0,0,0,1)
i9:SetAttribute("__mesh", false)
i9.Parent = i6
i6.Parent = i1
local i12 = Instance.new("Model")
i12.Name = "WeaponRack"
i12.WorldPivot = cf(-3.1040587,2.226972,5.788122,1,0,0.00000017484555,0,1,0,-0.00000017484555,0,1)
-- ScaleFactor WeaponRack 1.4000002
local i13 = Instance.new("Model")
i13.Name = "body"
i13.WorldPivot = cf(-3.1040587,2.226972,5.788122,1,0,0.00000020464783,0,1,0,-0.00000014504323,0,0.99999976)
-- ScaleFactor body 1.4000002
local i14 = Instance.new("Part")
i14.Name = "body_geom"
i14.Size = Vector3.new(2.6121886,3.8774612,1.4000001)
i14.CFrame = cf(-3.1,2.2387307,5.7999997,1,0,0.00000020464783,0,1,0,-0.00000014504323,0,0.99999976)
i14:SetAttribute("__mesh", true)
i14.Parent = i13
i13.Parent = i12
i12.Parent = i1
local i15 = Instance.new("Model")
i15.Name = "Mannequin"
i15.WorldPivot = cf(2.9899168,2.705358,5.6921873,1,0,0.00000017484555,0,1,0,-0.00000017484555,0,1)
-- ScaleFactor Mannequin 1.6000003
local i16 = Instance.new("Model")
i16.Name = "body"
i16.WorldPivot = cf(2.9899168,2.705358,5.6921873,1,0,0.00000020464783,0,1,0,-0.00000014504323,0,0.99999976)
-- ScaleFactor body 1.6000003
local i17 = Instance.new("Part")
i17.Name = "body_geom"
i17.Size = Vector3.new(2.1569164,4.7921677,1.6000003)
i17.CFrame = cf(2.9999998,2.6960838,5.7,1,0,0.00000020464783,0,1,0,-0.00000014504323,0,0.99999976)
i17:SetAttribute("__mesh", true)
i17.Parent = i16
i16.Parent = i15
i15.Parent = i1
local i18 = Instance.new("Model")
i18.Name = "Chest"
i18.WorldPivot = cf(10.221207,1.1014743,6.0211887,-0.00000004371139,0,-1,0,1,0,1,0,-0.00000004371139)
-- ScaleFactor Chest 1.0666667
local i19 = Instance.new("Model")
i19.Name = "body"
i19.WorldPivot = cf(10.221207,1.1014743,6.0211887,-0.00000007351371,0,-0.99999976,0,1,0,1,0,-0.000000013909055)
-- ScaleFactor body 1.0666667
local i20 = Instance.new("Part")
i20.Name = "body_geom"
i20.Size = Vector3.new(0.95845455,1.6000001,0.95672727)
i20.CFrame = cf(10.221609,1.1000922,6.020799,-0.00000007351371,0,-0.99999976,0,1,0,1,0,-0.000000013909055)
i20:SetAttribute("__mesh", true)
i20.Parent = i19
i19.Parent = i18
i18.Parent = i1
local i21 = Instance.new("Model")
i21.Name = "Bunk_R"
i21.WorldPivot = cf(9.297448,1.9357795,1.6051016,-0.00000004371139,0,1,0,1,0,-1,0,-0.00000004371139)
-- ScaleFactor Bunk_R 1.5197092
local i22 = Instance.new("Model")
i22.Name = "body"
i22.WorldPivot = cf(9.297448,1.9357795,1.6051016,-0.000000013909066,0,0.99999976,0,1,0,-1,0,-0.000000073513704)
-- ScaleFactor body 1.5197092
local i23 = Instance.new("Part")
i23.Name = "body_geom"
i23.Size = Vector3.new(3.799273,3.2632256,2.800001)
i23.CFrame = cf(9.299999,1.9316127,1.5999999,-0.000000013909066,0,0.99999976,0,1,0,-1,0,-0.000000073513704)
i23:SetAttribute("__mesh", true)
i23.Parent = i22
i22.Parent = i21
i21.Parent = i1
local i24 = Instance.new("Model")
i24.Name = "Table"
i24.WorldPivot = cf(-0.003104806,1.408115,1.995724,1,0,0,0,1,0,0,0,1)
-- ScaleFactor Table 0.89244646
local i25 = Instance.new("Model")
i25.Name = "body"
i25.WorldPivot = cf(-0.003104806,1.408115,1.995724,1,0,0.000000029802322,0,1,0,0.000000029802322,0,0.99999976)
-- ScaleFactor body 0.89244646
local i26 = Instance.new("Part")
i26.Name = "body_geom"
i26.Size = Vector3.new(3.4779253,2.231116,2.5500007)
i26.CFrame = cf(0.000000018859282,1.415558,2,1,0,0.000000029802322,0,1,0,0.000000029802322,0,0.99999976)
i26:SetAttribute("__mesh", true)
i26.Parent = i25
i25.Parent = i24
i24.Parent = i1
local i27 = Instance.new("Model")
i27.Name = "Barrel"
i27.WorldPivot = cf(-6.6938353,1.12635,5.5050354,-0.00000004371139,0,1,0,1,0,-1,0,-0.00000004371139)
local i28 = Instance.new("Model")
i28.Name = "body"
i28.WorldPivot = cf(-6.6938353,1.12635,5.5050354,-0.000000013909066,0,0.99999976,0,1,0,-1,0,-0.000000073513704)
local i29 = Instance.new("Part")
i29.Name = "body_geom"
i29.Size = Vector3.new(2,1.6387575,1.3396857)
i29.CFrame = cf(-6.7,1.1193787,5.5,-0.000000013909066,0,0.99999976,0,1,0,-1,0,-0.000000073513704)
i29:SetAttribute("__mesh", true)
i29.Parent = i28
i28.Parent = i27
i27.Parent = i1
local i30 = Instance.new("Model")
i30.Name = "Bunk_3"
i30.WorldPivot = cf(-9.302549,1.9357795,-0.5948983,-0.00000004371139,0,1,0,1,0,-1,0,-0.00000004371139)
-- ScaleFactor Bunk_3 1.5197092
local i31 = Instance.new("Model")
i31.Name = "body"
i31.WorldPivot = cf(-9.302549,1.9357795,-0.5948983,-0.000000013909066,0,0.99999976,0,1,0,-1,0,-0.000000073513704)
-- ScaleFactor body 1.5197092
local i32 = Instance.new("Part")
i32.Name = "body_geom"
i32.Size = Vector3.new(3.799273,3.2632256,2.800001)
i32.CFrame = cf(-9.299999,1.9316127,-0.59999996,-0.000000013909066,0,0.99999976,0,1,0,-1,0,-0.000000073513704)
i32:SetAttribute("__mesh", true)
i32.Parent = i31
i31.Parent = i30
i30.Parent = i1
local i33 = Instance.new("Model")
i33.Name = "Bunk_4"
i33.WorldPivot = cf(-9.302549,1.9357795,4.605465,-0.00000004371139,0,1,0,1,0,-1,0,-0.00000004371139)
-- ScaleFactor Bunk_4 1.5197092
local i34 = Instance.new("Model")
i34.Name = "body"
i34.WorldPivot = cf(-9.302549,1.9357795,4.605465,-0.000000013909066,0,0.99999976,0,1,0,-1,0,-0.000000073513704)
-- ScaleFactor body 1.5197092
local i35 = Instance.new("Part")
i35.Name = "body_geom"
i35.Size = Vector3.new(3.799273,3.2632256,2.800001)
i35.CFrame = cf(-9.299999,1.9316127,4.6003633,-0.000000013909066,0,0.99999976,0,1,0,-1,0,-0.000000073513704)
i35:SetAttribute("__mesh", true)
i35.Parent = i34
i34.Parent = i33
i33.Parent = i1
local i36 = Instance.new("Model")
i36.Name = "Bunk_5"
i36.WorldPivot = cf(-6.102548,1.9357795,-4.5952616,-0.00000004371139,0,1,0,1,0,-1,0,-0.00000004371139)
-- ScaleFactor Bunk_5 1.5197092
local i37 = Instance.new("Model")
i37.Name = "body"
i37.WorldPivot = cf(-6.102548,1.9357795,-4.5952616,-0.000000013909066,0,0.99999976,0,1,0,-1,0,-0.000000073513704)
-- ScaleFactor body 1.5197092
local i38 = Instance.new("Part")
i38.Name = "body_geom"
i38.Size = Vector3.new(3.799273,3.2632256,2.800001)
i38.CFrame = cf(-6.099998,1.9316127,-4.6003633,-0.000000013909066,0,0.99999976,0,1,0,-1,0,-0.000000073513704)
i38:SetAttribute("__mesh", true)
i38.Parent = i37
i37.Parent = i36
i36.Parent = i1
local i39 = Instance.new("Model")
i39.Name = "Bunk_6"
i39.WorldPivot = cf(9.297449,1.9357795,-4.5952616,-0.00000004371139,0,1,0,1,0,-1,0,-0.00000004371139)
-- ScaleFactor Bunk_6 1.5197092
local i40 = Instance.new("Model")
i40.Name = "body"
i40.WorldPivot = cf(9.297449,1.9357795,-4.5952616,-0.000000013909066,0,0.99999976,0,1,0,-1,0,-0.000000073513704)
-- ScaleFactor body 1.5197092
local i41 = Instance.new("Part")
i41.Name = "body_geom"
i41.Size = Vector3.new(3.799273,3.2632256,2.800001)
i41.CFrame = cf(9.299999,1.9316127,-4.6003633,-0.000000013909066,0,0.99999976,0,1,0,-1,0,-0.000000073513704)
i41:SetAttribute("__mesh", true)
i41.Parent = i40
i40.Parent = i39
i39.Parent = i1
i1.PrimaryPart = i2
i1.Parent = store
local i42 = Instance.new("Model")
i42.Name = "Kingdom_Barracks"
i42.WorldPivot = cf(-0.05435705,384.96826,-1190.5548,1,0,0,0,1,0,0,0,1)
i42:SetAttribute("DoorArch", "-3.3,3.3,7.5,0.5")
i42:SetAttribute("Fit", 1.25)
i42:SetAttribute("RoomRect", "0.1333,0.8667,0.1896,0.8293")
i42:SetAttribute("Yaw", 180.0)
local i43 = Instance.new("Model")
i43.Name = "walls"
i43.WorldPivot = cf(-0.05435705,384.96826,-1190.5548,1,0,0,0,1,0,0,0,1)
local i44 = Instance.new("Part")
i44.Name = "walls_geom"
i44.Size = Vector3.new(21.845512,20,15.482294)
i44.CFrame = cf(0,384.92932,-1190.527,1,0,0,0,1,0,0,0,1)
i44:SetAttribute("__mesh", true)
i44.Parent = i43
i43.Parent = i42
local i45 = Instance.new("Model")
i45.Name = "roof"
i45.WorldPivot = cf(-0.05435705,384.96826,-1190.5548,1,0,0,0,1,0,0,0,1)
local i46 = Instance.new("Part")
i46.Name = "roof_geom"
i46.Size = Vector3.new(20.078121,5.9749556,13.181137)
i46.CFrame = cf(-0.079396725,390.54617,-1190.5123,1,0,0,0,1,0,0,0,1)
i46:SetAttribute("__mesh", true)
i46.Parent = i45
i45.Parent = i42
local i47 = Instance.new("Model")
i47.Name = "door"
i47.WorldPivot = cf(-0.05435705,384.96826,-1190.5548,1,0,0,0,1,0,0,0,1)
local i48 = Instance.new("Part")
i48.Name = "door_geom"
i48.Size = Vector3.new(7.01337,7.056371,1.814167)
i48.CFrame = cf(-0.025453806,378.74435,-1196.3613,1,0,0,0,1,0,0,0,1)
i48:SetAttribute("__mesh", true)
i48.Parent = i47
i47.Parent = i42
i42.Parent = store
local i49 = Instance.new("Model")
i49.Name = "Kingdom_Citadel"
i49.WorldPivot = cf(-0.08606911,389.45313,-1190.5083,1,0,0,0,1,0,0,0,1)
i49:SetAttribute("DoorArch", "-5,5,10,0.3")
i49:SetAttribute("RoofAt", 1.0)
i49:SetAttribute("RoomRect", "0.14,0.86,0.14,0.86")
i49:SetAttribute("Yaw", 0.0)
local i50 = Instance.new("Model")
i50.Name = "keep"
i50.WorldPivot = cf(-0.08606911,389.45313,-1190.5083,1,0,0,0,1,0,0,0,1)
local i51 = Instance.new("Part")
i51.Name = "keep_geom"
i51.Size = Vector3.new(28,28.85735,22.9503)
i51.CFrame = cf(0.00034236908,389.35776,-1190.527,1,0,0,0,1,0,0,0,1)
i51:SetAttribute("__mesh", true)
i51.Parent = i50
i50.Parent = i49
local i52 = Instance.new("Model")
i52.Name = "door"
i52.WorldPivot = cf(-0.08606911,389.45313,-1190.5083,1,0,0,0,1,0,0,0,1)
local i53 = Instance.new("Part")
i53.Name = "door_geom"
i53.Size = Vector3.new(11.552584,14.884224,2.9020324)
i53.CFrame = cf(-0.050194025,382.4068,-1198.7213,1,0,0,0,1,0,0,0,1)
i53:SetAttribute("__mesh", true)
i53.Parent = i52
i52.Parent = i49
local i54 = Instance.new("Part")
i54.Name = "ArchFill_PostL"
i54.Size = Vector3.new(1.9096782,8.487459,0.25462377)
i54.CFrame = cf(-5.240664,381.41733,-1198.9296,1,0,0,0,1,0,0,0,1)
i54:SetAttribute("__mesh", false)
i54.Parent = i49
local i55 = Instance.new("Part")
i55.Name = "ArchFill_PostR"
i55.Size = Vector3.new(1.9096782,8.487459,0.25462377)
i55.CFrame = cf(5.241348,381.41733,-1198.9296,1,0,0,0,1,0,0,0,1)
i55:SetAttribute("__mesh", false)
i55.Parent = i49
local i56 = Instance.new("Part")
i56.Name = "ArchFill_Transom"
i56.Size = Vector3.new(12.39169,3.2252343,0.21218647)
i56.CFrame = cf(0.00034209716,387.27368,-1198.9083,1,0,0,0,1,0,0,0,1)
i56:SetAttribute("__mesh", false)
i56.Parent = i49
local i57 = Instance.new("Part")
i57.Name = "ArchFill_Lintel"
i57.Size = Vector3.new(10.524448,0.5941221,0.25462377)
i57.CFrame = cf(0.00034209716,385.95813,-1199.0994,1,0,0,0,1,0,0,0,1)
i57:SetAttribute("__mesh", false)
i57.Parent = i49
i49.Parent = store
local i58 = Instance.new("Model")
i58.Name = "Kingdom_Citadel_Interior"
local i59 = Instance.new("Part")
i59.Name = "Origin"
i59.Size = Vector3.new(0.2,0.2,0.2)
i59.CFrame = cf(0,1000,0,1,0,0,0,1,0,0,0,1)
i59:SetAttribute("__mesh", false)
i59.Parent = i58
local i60 = Instance.new("Model")
i60.Name = "Throne"
i60.WorldPivot = cf(-0.0049937963,1003.9278,8.096949,1,0,0,0,1,0,0,0,1)
-- ScaleFactor Throne 1.000049
local i61 = Instance.new("Model")
i61.Name = "body"
i61.WorldPivot = cf(-0.0049937963,1003.9278,8.096949,1,0,0,0,1,0,0,0,1)
-- ScaleFactor body 1.000049
local i62 = Instance.new("Part")
i62.Name = "body_geom"
i62.Size = Vector3.new(3.2068894,4.8477106,3.2001567)
i62.CFrame = cf(0.0000000060535967,1003.9238,8.1,1,0,0,0,1,0,0,0,1)
i62:SetAttribute("__mesh", true)
i62.Parent = i61
i61.Parent = i60
i60.Parent = i58
local i63 = Instance.new("Model")
i63.Name = "Banner_L"
i63.WorldPivot = cf(-7.603446,1002.0006,8.995728,1,0,0,0,1,0,0,0,1)
-- ScaleFactor Banner_L 1.0000247
local i64 = Instance.new("Model")
i64.Name = "body"
i64.WorldPivot = cf(-7.603446,1002.0006,8.995728,1,0,0,0,1,0,0,0,1)
-- ScaleFactor body 1.0000247
local i65 = Instance.new("Part")
i65.Name = "body_geom"
i65.Size = Vector3.new(1.463776,3.3916914,1.2000295)
i65.CFrame = cf(-7.600001,1001.9958,9,1,0,0,0,1,0,0,0,1)
i65:SetAttribute("__mesh", true)
i65.Parent = i64
i64.Parent = i63
i63.Parent = i58
local i66 = Instance.new("Model")
i66.Name = "Banner_R"
i66.WorldPivot = cf(7.596554,1002.0006,8.995728,1,0,0,0,1,0,0,0,1)
-- ScaleFactor Banner_R 1.0000247
local i67 = Instance.new("Model")
i67.Name = "body"
i67.WorldPivot = cf(7.596554,1002.0006,8.995728,1,0,0,0,1,0,0,0,1)
-- ScaleFactor body 1.0000247
local i68 = Instance.new("Part")
i68.Name = "body_geom"
i68.Size = Vector3.new(1.463776,3.3916914,1.2000295)
i68.CFrame = cf(7.599999,1001.9958,9,1,0,0,0,1,0,0,0,1)
i68:SetAttribute("__mesh", true)
i68.Parent = i67
i67.Parent = i66
i66.Parent = i58
local i69 = Instance.new("Model")
i69.Name = "Banner_SL"
i69.WorldPivot = cf(-10.195727,1002.0006,-1.8034458,-0.00000004371139,0,-1,0,1,0,1,0,-0.00000004371139)
-- ScaleFactor Banner_SL 1.0000247
local i70 = Instance.new("Model")
i70.Name = "body"
i70.WorldPivot = cf(-10.195727,1002.0006,-1.8034458,-0.00000004371139,0,-1,0,1,0,1,0,-0.00000004371139)
-- ScaleFactor body 1.0000247
local i71 = Instance.new("Part")
i71.Name = "body_geom"
i71.Size = Vector3.new(1.463776,3.3916914,1.2000295)
i71.CFrame = cf(-10.2,1001.9958,-1.8000004,-0.00000004371139,0,-1,0,1,0,1,0,-0.00000004371139)
i71:SetAttribute("__mesh", true)
i71.Parent = i70
i70.Parent = i69
i69.Parent = i58
local i72 = Instance.new("Model")
i72.Name = "Banner_SR"
i72.WorldPivot = cf(10.195727,1002.0006,-1.7965541,-0.00000004371139,0,1,0,1,0,-1,0,-0.00000004371139)
-- ScaleFactor Banner_SR 1.0000247
local i73 = Instance.new("Model")
i73.Name = "body"
i73.WorldPivot = cf(10.195727,1002.0006,-1.7965541,-0.00000004371139,0,1,0,1,0,-1,0,-0.00000004371139)
-- ScaleFactor body 1.0000247
local i74 = Instance.new("Part")
i74.Name = "body_geom"
i74.Size = Vector3.new(1.463776,3.3916914,1.2000295)
i74.CFrame = cf(10.2,1001.9958,-1.7999995,-0.00000004371139,0,1,0,1,0,-1,0,-0.00000004371139)
i74:SetAttribute("__mesh", true)
i74.Parent = i73
i73.Parent = i72
i72.Parent = i58
local i75 = Instance.new("Model")
i75.Name = "Brazier"
i75.WorldPivot = cf(-3.6015317,1001.8562,4.296582,1,0,0,0,1,0,0,0,1)
local i76 = Instance.new("Model")
i76.Name = "body"
i76.WorldPivot = cf(-3.6015317,1001.8562,4.296582,1,0,0,0,1,0,0,0,1)
local i77 = Instance.new("Part")
i77.Name = "body_geom"
i77.Size = Vector3.new(2.1870725,3.1071963,2.2)
i77.CFrame = cf(-3.6,1001.85364,4.3,1,0,0,0,1,0,0,0,1)
i77:SetAttribute("__mesh", true)
i77.Parent = i76
i76.Parent = i75
i75.Parent = i58
local i79 = Instance.new("Model")
i79.Name = "Brazier"
i79.WorldPivot = cf(3.598468,1001.8562,4.296582,1,0,0,0,1,0,0,0,1)
local i80 = Instance.new("Model")
i80.Name = "body"
i80.WorldPivot = cf(3.598468,1001.8562,4.296582,1,0,0,0,1,0,0,0,1)
local i81 = Instance.new("Part")
i81.Name = "body_geom"
i81.Size = Vector3.new(2.1870725,3.1071963,2.2)
i81.CFrame = cf(3.6,1001.85364,4.3,1,0,0,0,1,0,0,0,1)
i81:SetAttribute("__mesh", true)
i81.Parent = i80
i80.Parent = i79
i79.Parent = i58
local i83 = Instance.new("Model")
i83.Name = "Candelabrum"
i83.WorldPivot = cf(-9.903427,1002.1929,-8.407934,1,0,0,0,1,0,0,0,1)
-- ScaleFactor Candelabrum 1.000049
local i84 = Instance.new("Model")
i84.Name = "body"
i84.WorldPivot = cf(-9.903427,1002.1929,-8.407934,1,0,0,0,1,0,0,0,1)
-- ScaleFactor body 1.000049
local i85 = Instance.new("Part")
i85.Name = "body_geom"
i85.Size = Vector3.new(1.6000785,3.774905,1.5775821)
i85.CFrame = cf(-9.9,1002.18744,-8.4,1,0,0,0,1,0,0,0,1)
i85:SetAttribute("__mesh", true)
i85.Parent = i84
i84.Parent = i83
i83.Parent = i58
local i87 = Instance.new("Model")
i87.Name = "Candelabrum"
i87.WorldPivot = cf(-9.903427,1002.1929,8.592066,1,0,0,0,1,0,0,0,1)
-- ScaleFactor Candelabrum 1.000049
local i88 = Instance.new("Model")
i88.Name = "body"
i88.WorldPivot = cf(-9.903427,1002.1929,8.592066,1,0,0,0,1,0,0,0,1)
-- ScaleFactor body 1.000049
local i89 = Instance.new("Part")
i89.Name = "body_geom"
i89.Size = Vector3.new(1.6000785,3.774905,1.5775821)
i89.CFrame = cf(-9.9,1002.18744,8.6,1,0,0,0,1,0,0,0,1)
i89:SetAttribute("__mesh", true)
i89.Parent = i88
i88.Parent = i87
i87.Parent = i58
local i91 = Instance.new("Model")
i91.Name = "Candelabrum"
i91.WorldPivot = cf(9.896572,1002.1929,-8.407934,1,0,0,0,1,0,0,0,1)
-- ScaleFactor Candelabrum 1.000049
local i92 = Instance.new("Model")
i92.Name = "body"
i92.WorldPivot = cf(9.896572,1002.1929,-8.407934,1,0,0,0,1,0,0,0,1)
-- ScaleFactor body 1.000049
local i93 = Instance.new("Part")
i93.Name = "body_geom"
i93.Size = Vector3.new(1.6000785,3.774905,1.5775821)
i93.CFrame = cf(9.9,1002.18744,-8.4,1,0,0,0,1,0,0,0,1)
i93:SetAttribute("__mesh", true)
i93.Parent = i92
i92.Parent = i91
i91.Parent = i58
local i95 = Instance.new("Model")
i95.Name = "Candelabrum"
i95.WorldPivot = cf(9.896572,1002.1929,8.592066,1,0,0,0,1,0,0,0,1)
-- ScaleFactor Candelabrum 1.000049
local i96 = Instance.new("Model")
i96.Name = "body"
i96.WorldPivot = cf(9.896572,1002.1929,8.592066,1,0,0,0,1,0,0,0,1)
-- ScaleFactor body 1.000049
local i97 = Instance.new("Part")
i97.Name = "body_geom"
i97.Size = Vector3.new(1.6000785,3.774905,1.5775821)
i97.CFrame = cf(9.9,1002.18744,8.6,1,0,0,0,1,0,0,0,1)
i97:SetAttribute("__mesh", true)
i97.Parent = i96
i96.Parent = i95
i95.Parent = i58
local i99 = Instance.new("Model")
i99.Name = "MapTable"
i99.WorldPivot = cf(-8.90476,1001.3157,-0.998016,-0.00000004371139,0,1,0,1,0,-1,0,-0.00000004371139)
local i100 = Instance.new("Model")
i100.Name = "body"
i100.WorldPivot = cf(-8.90476,1001.3157,-0.998016,-0.00000004371139,0,1,0,1,0,-1,0,-0.00000004371139)
local i101 = Instance.new("Part")
i101.Name = "body_geom"
i101.Size = Vector3.new(3.610031,2.0390975,3.6)
i101.CFrame = cf(-8.9,1001.3196,-1,-0.00000004371139,0,1,0,1,0,-1,0,-0.00000004371139)
i101:SetAttribute("__mesh", true)
i101.Parent = i100
i100.Parent = i99
i99.Parent = i58
local i102 = Instance.new("Model")
i102.Name = "Chest"
i102.WorldPivot = cf(9.601465,1001.4042,-2.5990946,-0.00000004371139,0,-1,0,1,0,1,0,-0.00000004371139)
-- ScaleFactor Chest 1.0000489
local i103 = Instance.new("Model")
i103.Name = "body"
i103.WorldPivot = cf(9.601465,1001.4042,-2.5990946,-0.00000004371139,0,-1,0,1,0,1,0,-0.00000004371139)
-- ScaleFactor body 1.0000489
local i104 = Instance.new("Part")
i104.Name = "body_geom"
i104.Size = Vector3.new(2.1423638,2.2001076,1.6962584)
i104.CFrame = cf(9.6,1001.4,-2.5999734,-0.00000004371139,0,-1,0,1,0,1,0,-0.00000004371139)
i104:SetAttribute("__mesh", true)
i104.Parent = i103
i103.Parent = i102
i102.Parent = i58
local i105 = Instance.new("Model")
i105.Name = "Chest"
i105.WorldPivot = cf(9.601465,1001.4042,0.90090513,-0.00000004371139,0,-1,0,1,0,1,0,-0.00000004371139)
-- ScaleFactor Chest 1.0000489
local i106 = Instance.new("Model")
i106.Name = "body"
i106.WorldPivot = cf(9.601465,1001.4042,0.90090513,-0.00000004371139,0,-1,0,1,0,1,0,-0.00000004371139)
-- ScaleFactor body 1.0000489
local i107 = Instance.new("Part")
i107.Name = "body_geom"
i107.Size = Vector3.new(2.1423638,2.2001076,1.6962584)
i107.CFrame = cf(9.6,1001.4,0.9000262,-0.00000004371139,0,-1,0,1,0,1,0,-0.00000004371139)
i107:SetAttribute("__mesh", true)
i107.Parent = i106
i106.Parent = i105
i105.Parent = i58
local i108 = Instance.new("Part")
i108.Name = "Dais"
i108.Size = Vector3.new(10,1.2,3.9)
i108.CFrame = cf(0,1000.9,7.75,1,0,0,0,1,0,0,0,1)
i108:SetAttribute("__mesh", false)
i108.Parent = i58
local i109 = Instance.new("Part")
i109.Name = "DaisStep"
i109.Size = Vector3.new(7,0.6,1)
i109.CFrame = cf(0,1000.6,5.3,1,0,0,0,1,0,0,0,1)
i109:SetAttribute("__mesh", false)
i109.Parent = i58
local i110 = Instance.new("Part")
i110.Name = "Carpet"
i110.Size = Vector3.new(4,0.08,15.4)
i110.CFrame = cf(0,1000.34,-2.5,1,0,0,0,1,0,0,0,1)
i110:SetAttribute("__mesh", false)
i110.Parent = i58
local i111 = Instance.new("Part")
i111.Name = "CarpetDais"
i111.Size = Vector3.new(3,0.06,2.4)
i111.CFrame = cf(0,1001.53,6.6,1,0,0,0,1,0,0,0,1)
i111:SetAttribute("__mesh", false)
i111.Parent = i58
local i112 = Instance.new("Part")
i112.Name = "ColumnBase"
i112.Size = Vector3.new(2.2,0.6,2.2)
i112.CFrame = cf(-7.2,1000.6,-5.5,1,0,0,0,1,0,0,0,1)
i112:SetAttribute("__mesh", false)
i112.Parent = i58
local i113 = Instance.new("Part")
i113.Name = "Column"
i113.Size = Vector3.new(12.9,1.6,1.6)
i113.CFrame = cf(-7.2,1007.35,-5.5,-0.00000004371139,-1,0,1,-0.00000004371139,0,0,0,1)
i113:SetAttribute("__mesh", false)
i113.Parent = i58
local i114 = Instance.new("Part")
i114.Name = "ColumnCap"
i114.Size = Vector3.new(2.2,0.6,2.2)
i114.CFrame = cf(-7.2,1013.7,-5.5,1,0,0,0,1,0,0,0,1)
i114:SetAttribute("__mesh", false)
i114.Parent = i58
local i115 = Instance.new("Part")
i115.Name = "ColumnBase"
i115.Size = Vector3.new(2.2,0.6,2.2)
i115.CFrame = cf(-7.2,1000.6,3.5,1,0,0,0,1,0,0,0,1)
i115:SetAttribute("__mesh", false)
i115.Parent = i58
local i116 = Instance.new("Part")
i116.Name = "Column"
i116.Size = Vector3.new(12.9,1.6,1.6)
i116.CFrame = cf(-7.2,1007.35,3.5,-0.00000004371139,-1,0,1,-0.00000004371139,0,0,0,1)
i116:SetAttribute("__mesh", false)
i116.Parent = i58
local i117 = Instance.new("Part")
i117.Name = "ColumnCap"
i117.Size = Vector3.new(2.2,0.6,2.2)
i117.CFrame = cf(-7.2,1013.7,3.5,1,0,0,0,1,0,0,0,1)
i117:SetAttribute("__mesh", false)
i117.Parent = i58
local i118 = Instance.new("Part")
i118.Name = "ColumnBase"
i118.Size = Vector3.new(2.2,0.6,2.2)
i118.CFrame = cf(7.2,1000.6,-5.5,1,0,0,0,1,0,0,0,1)
i118:SetAttribute("__mesh", false)
i118.Parent = i58
local i119 = Instance.new("Part")
i119.Name = "Column"
i119.Size = Vector3.new(12.9,1.6,1.6)
i119.CFrame = cf(7.2,1007.35,-5.5,-0.00000004371139,-1,0,1,-0.00000004371139,0,0,0,1)
i119:SetAttribute("__mesh", false)
i119.Parent = i58
local i120 = Instance.new("Part")
i120.Name = "ColumnCap"
i120.Size = Vector3.new(2.2,0.6,2.2)
i120.CFrame = cf(7.2,1013.7,-5.5,1,0,0,0,1,0,0,0,1)
i120:SetAttribute("__mesh", false)
i120.Parent = i58
local i121 = Instance.new("Part")
i121.Name = "ColumnBase"
i121.Size = Vector3.new(2.2,0.6,2.2)
i121.CFrame = cf(7.2,1000.6,3.5,1,0,0,0,1,0,0,0,1)
i121:SetAttribute("__mesh", false)
i121.Parent = i58
local i122 = Instance.new("Part")
i122.Name = "Column"
i122.Size = Vector3.new(12.9,1.6,1.6)
i122.CFrame = cf(7.2,1007.35,3.5,-0.00000004371139,-1,0,1,-0.00000004371139,0,0,0,1)
i122:SetAttribute("__mesh", false)
i122.Parent = i58
local i123 = Instance.new("Part")
i123.Name = "ColumnCap"
i123.Size = Vector3.new(2.2,0.6,2.2)
i123.CFrame = cf(7.2,1013.7,3.5,1,0,0,0,1,0,0,0,1)
i123:SetAttribute("__mesh", false)
i123.Parent = i58
i58.PrimaryPart = i59
i58.Parent = store
local i124 = Instance.new("Model")
i124.Name = "Midnight_Barracks"
i124.WorldPivot = cf(-0.031988144,384.97623,-1190.5553,1,0,0,0,1,0,0,0,1)
i124:SetAttribute("DoorArch", "-7.6,7.6,12.5,0.5")
i124:SetAttribute("Fit", 1.25)
i124:SetAttribute("RoomRect", "0.0816,0.9217,0.2088,0.7407")
i124:SetAttribute("Yaw", 180.0)
local i125 = Instance.new("Model")
i125.Name = "walls"
i125.WorldPivot = cf(-0.031988144,384.97623,-1190.5553,1,0,0,0,1,0,0,0,1)
local i126 = Instance.new("Part")
i126.Name = "walls_geom"
i126.Size = Vector3.new(19.342161,13.624472,15.4151325)
i126.CFrame = cf(-0.00023646356,381.74173,-1190.6752,1,0,0,0,1,0,0,0,1)
i126:SetAttribute("__mesh", true)
i126.Parent = i125
i125.Parent = i124
local i127 = Instance.new("Model")
i127.Name = "roof"
i127.WorldPivot = cf(-0.031988144,384.97623,-1190.5553,1,0,0,0,1,0,0,0,1)
local i128 = Instance.new("Part")
i128.Name = "roof_geom"
i128.Size = Vector3.new(18.967028,6.87387,14.489669)
i128.CFrame = cf(-0.0071187974,391.49255,-1189.916,1,0,0,0,1,0,0,0,1)
i128:SetAttribute("__mesh", true)
i128.Parent = i127
i127.Parent = i124
local i129 = Instance.new("Model")
i129.Name = "door"
i129.WorldPivot = cf(-0.031988144,384.97623,-1190.5553,1,0,0,0,1,0,0,0,1)
local i130 = Instance.new("Part")
i130.Name = "door_geom"
i130.Size = Vector3.new(12.607156,9.564991,2.6044064)
i130.CFrame = cf(0.041276027,379.83902,-1195.6683,1,0,0,0,1,0,0,0,1)
i130:SetAttribute("__mesh", true)
i130.Parent = i129
i129.Parent = i124
i124.Parent = store
local i131 = Instance.new("Model")
i131.Name = "Midnight_Citadel"
i131.WorldPivot = cf(-0.08325386,390.6643,-1190.5344,1,0,0,0,1,0,0,0,1)
i131:SetAttribute("DoorArch", "-4.4,4.4,13.5,0.5")
i131:SetAttribute("RoofAt", 1.0)
i131:SetAttribute("RoomRect", "0.2104,0.7875,0.2380,0.7942")
i131:SetAttribute("Yaw", 0.0)
local i132 = Instance.new("Model")
i132.Name = "keep"
i132.WorldPivot = cf(-0.08325386,390.6643,-1190.5344,1,0,0,0,1,0,0,0,1)
local i133 = Instance.new("Part")
i133.Name = "keep_geom"
i133.Size = Vector3.new(28,32.76394,27.665611)
i133.CFrame = cf(0,390.64655,-1190.5262,1,0,0,0,1,0,0,0,1)
i133:SetAttribute("__mesh", true)
i133.Parent = i132
i132.Parent = i131
local i134 = Instance.new("Model")
i134.Name = "door"
i134.WorldPivot = cf(-0.08325386,390.6643,-1190.5344,1,0,0,0,1,0,0,0,1)
local i135 = Instance.new("Part")
i135.Name = "door_geom"
i135.Size = Vector3.new(11.877089,18.760777,4.449446)
i135.CFrame = cf(-0.01689601,383.60385,-1200.6693,1,0,0,0,1,0,0,0,1)
i135:SetAttribute("__mesh", true)
i135.Parent = i134
i134.Parent = i131
i131.Parent = store
local i136 = Instance.new("Model")
i136.Name = "Midnight_Barracks_Interior"
local i137 = Instance.new("Part")
i137.Name = "Origin"
i137.Size = Vector3.new(0.2,0.2,0.2)
i137.CFrame = cf(0,1000,0,1,0,0,0,1,0,0,0,1)
i137:SetAttribute("__mesh", false)
i137.Parent = i136
local i138 = Instance.new("Model")
i138.Name = "Cot"
i138.WorldPivot = cf(-10.404516,1001.35974,-2.6944075,-0.00000004371139,0,1,0,1,0,-1,0,-0.00000004371139)
-- ScaleFactor Cot 0.88335496
local i139 = Instance.new("Model")
i139.Name = "body"
i139.WorldPivot = cf(-10.404516,1001.35974,-2.6944075,-0.00000004371139,0,1,0,1,0,-1,0,-0.00000004371139)
-- ScaleFactor body 0.88335496
local i140 = Instance.new("Part")
i140.Name = "body_geom"
i140.Size = Vector3.new(5.30013,2.107565,2.4506707)
i140.CFrame = cf(-10.399987,1001.35376,-2.7,-0.00000004371139,0,1,0,1,0,-1,0,-0.00000004371139)
i140:SetAttribute("__mesh", true)
i140.Parent = i139
i139.Parent = i138
i138.Parent = i136
local i141 = Instance.new("Model")
i141.Name = "Cot"
i141.WorldPivot = cf(-10.404516,1001.35974,2.7055926,-0.00000004371139,0,1,0,1,0,-1,0,-0.00000004371139)
-- ScaleFactor Cot 0.88335496
local i142 = Instance.new("Model")
i142.Name = "body"
i142.WorldPivot = cf(-10.404516,1001.35974,2.7055926,-0.00000004371139,0,1,0,1,0,-1,0,-0.00000004371139)
-- ScaleFactor body 0.88335496
local i143 = Instance.new("Part")
i143.Name = "body_geom"
i143.Size = Vector3.new(5.30013,2.107565,2.4506707)
i143.CFrame = cf(-10.399987,1001.35376,2.7,-0.00000004371139,0,1,0,1,0,-1,0,-0.00000004371139)
i143:SetAttribute("__mesh", true)
i143.Parent = i142
i142.Parent = i141
i141.Parent = i136
local i144 = Instance.new("Model")
i144.Name = "Cot"
i144.WorldPivot = cf(10.395483,1001.35974,-2.6944075,-0.00000004371139,0,1,0,1,0,-1,0,-0.00000004371139)
-- ScaleFactor Cot 0.88335496
local i145 = Instance.new("Model")
i145.Name = "body"
i145.WorldPivot = cf(10.395483,1001.35974,-2.6944075,-0.00000004371139,0,1,0,1,0,-1,0,-0.00000004371139)
-- ScaleFactor body 0.88335496
local i146 = Instance.new("Part")
i146.Name = "body_geom"
i146.Size = Vector3.new(5.30013,2.107565,2.4506707)
i146.CFrame = cf(10.400012,1001.35376,-2.7,-0.00000004371139,0,1,0,1,0,-1,0,-0.00000004371139)
i146:SetAttribute("__mesh", true)
i146.Parent = i145
i145.Parent = i144
i144.Parent = i136
local i147 = Instance.new("Model")
i147.Name = "Cot"
i147.WorldPivot = cf(10.395483,1001.35974,2.7055926,-0.00000004371139,0,1,0,1,0,-1,0,-0.00000004371139)
-- ScaleFactor Cot 0.88335496
local i148 = Instance.new("Model")
i148.Name = "body"
i148.WorldPivot = cf(10.395483,1001.35974,2.7055926,-0.00000004371139,0,1,0,1,0,-1,0,-0.00000004371139)
-- ScaleFactor body 0.88335496
local i149 = Instance.new("Part")
i149.Name = "body_geom"
i149.Size = Vector3.new(5.30013,2.107565,2.4506707)
i149.CFrame = cf(10.400012,1001.35376,2.7,-0.00000004371139,0,1,0,1,0,-1,0,-0.00000004371139)
i149:SetAttribute("__mesh", true)
i149.Parent = i148
i148.Parent = i147
i147.Parent = i136
local i150 = Instance.new("Model")
i150.Name = "Alchemy"
i150.WorldPivot = cf(-5.204075,1002.1052,4.3954835,1,0,0,0,1,0,0,0,1)
-- ScaleFactor Alchemy 1.0000246
local i151 = Instance.new("Model")
i151.Name = "body"
i151.WorldPivot = cf(-5.204075,1002.1052,4.3954835,1,0,0,0,1,0,0,0,1)
-- ScaleFactor body 1.0000246
local i152 = Instance.new("Part")
i152.Name = "body_geom"
i152.Size = Vector3.new(3.1451802,3.6000884,2.233854)
i152.CFrame = cf(-5.2,1002.0999,4.4,1,0,0,0,1,0,0,0,1)
i152:SetAttribute("__mesh", true)
i152.Parent = i151
i151.Parent = i150
i150.Parent = i136
local i154 = Instance.new("Model")
i154.Name = "Coil"
i154.WorldPivot = cf(-0.0027463436,1003.19824,4.2902346,1,0,0,0,1,0,0,0,1)
-- ScaleFactor Coil 0.96044856
local i155 = Instance.new("Model")
i155.Name = "body"
i155.WorldPivot = cf(-0.0027463436,1003.19824,4.2902346,1,0,0,0,1,0,0,0,1)
-- ScaleFactor body 0.96044856
local i156 = Instance.new("Part")
i156.Name = "body_geom"
i156.Size = Vector3.new(2.324724,5.7626915,2.4001176)
i156.CFrame = cf(0.000000033294782,1003.1813,4.299966,1,0,0,0,1,0,0,0,1)
i156:SetAttribute("__mesh", true)
i156.Parent = i155
i155.Parent = i154
i154.Parent = i136
local i158 = Instance.new("Model")
i158.Name = "Shelf"
i158.WorldPivot = cf(5.1937814,1002.8778,5.193042,1,0,0,0,1,0,0,0,1)
-- ScaleFactor Shelf 0.92857146
local i159 = Instance.new("Model")
i159.Name = "body"
i159.WorldPivot = cf(5.1937814,1002.8778,5.193042,1,0,0,0,1,0,0,0,1)
-- ScaleFactor body 0.92857146
local i160 = Instance.new("Part")
i160.Name = "body_geom"
i160.Size = Vector3.new(1.9681162,5.1417265,1.3000001)
i160.CFrame = cf(5.2,1002.8708,5.1999564,1,0,0,0,1,0,0,0,1)
i160:SetAttribute("__mesh", true)
i160.Parent = i159
i159.Parent = i158
i158.Parent = i136
local i161 = Instance.new("Model")
i161.Name = "Cauldron"
i161.WorldPivot = cf(-6.8022404,1001.59,0.5976807,1,0,0,0,1,0,0,0,1)
-- ScaleFactor Cauldron 0.9285714
local i162 = Instance.new("Model")
i162.Name = "body"
i162.WorldPivot = cf(-6.8022404,1001.59,0.5976807,1,0,0,0,1,0,0,0,1)
-- ScaleFactor body 0.9285714
local i163 = Instance.new("Part")
i163.Name = "body_geom"
i163.Size = Vector3.new(2.0383463,2.6,2.0688803)
i163.CFrame = cf(-6.7999997,1001.6,0.5999477,1,0,0,0,1,0,0,0,1)
i163:SetAttribute("__mesh", true)
i163.Parent = i162
i162.Parent = i161
i161.Parent = i136
local i165 = Instance.new("Model")
i165.Name = "Candelabrum"
i165.WorldPivot = cf(7.995685,1001.9342,4.5956054,1,0,0,0,1,0,0,0,1)
-- ScaleFactor Candelabrum 0.9375459
local i166 = Instance.new("Model")
i166.Name = "body"
i166.WorldPivot = cf(7.995685,1001.9342,4.5956054,1,0,0,0,1,0,0,0,1)
-- ScaleFactor body 0.9375459
local i167 = Instance.new("Part")
i167.Name = "body_geom"
i167.Size = Vector3.new(1.4938203,3.2628074,1.5000734)
i167.CFrame = cf(8,1001.9314,4.599954,1,0,0,0,1,0,0,0,1)
i167:SetAttribute("__mesh", true)
i167.Parent = i166
i166.Parent = i165
i165.Parent = i136
local i169 = Instance.new("Model")
i169.Name = "Web_L"
i169.WorldPivot = cf(-11.40074,1008.709,5.3963256,0.70710677,0,-0.70710677,0,1,0,0.70710677,0,0.70710677)
local i170 = Instance.new("Model")
i170.Name = "body"
i170.WorldPivot = cf(-11.40074,1008.709,5.3963256,0.70710677,0,-0.70710677,0,1,0,0.70710677,0,0.70710677)
local i171 = Instance.new("Part")
i171.Name = "body_geom"
i171.Size = Vector3.new(1.7521302,2.4152977,0.4)
i171.CFrame = cf(-11.399992,1008.7076,5.4000077,0.70710677,0,-0.70710677,0,1,0,0.70710677,0,0.70710677)
i171:SetAttribute("__mesh", true)
i171.Parent = i170
i170.Parent = i169
i169.Parent = i136
local i172 = Instance.new("Model")
i172.Name = "Web_R"
i172.WorldPivot = cf(11.396325,1008.709,5.40074,0.70710677,0,0.70710677,0,1,0,-0.70710677,0,0.70710677)
local i173 = Instance.new("Model")
i173.Name = "body"
i173.WorldPivot = cf(11.396325,1008.709,5.40074,0.70710677,0,0.70710677,0,1,0,-0.70710677,0,0.70710677)
local i174 = Instance.new("Part")
i174.Name = "body_geom"
i174.Size = Vector3.new(1.7521302,2.4152977,0.4)
i174.CFrame = cf(11.400007,1008.7076,5.3999925,0.70710677,0,0.70710677,0,1,0,-0.70710677,0,0.70710677)
i174:SetAttribute("__mesh", true)
i174.Parent = i173
i173.Parent = i172
i172.Parent = i136
i136.PrimaryPart = i137
i136.Parent = store
local i175 = Instance.new("Model")
i175.Name = "Midnight_Citadel_Interior"
local i176 = Instance.new("Part")
i176.Name = "Origin"
i176.Size = Vector3.new(0.2,0.2,0.2)
i176.CFrame = cf(0,1000,0,1,0,0,0,1,0,0,0,1)
i176:SetAttribute("__mesh", false)
i176.Parent = i175
local i177 = Instance.new("Model")
i177.Name = "Throne"
i177.WorldPivot = cf(-0.003816247,1004.2366,5.894629,1,0,0,0,1,0,0,0,1)
-- ScaleFactor Throne 0.9500116
local i178 = Instance.new("Model")
i178.Name = "body"
i178.WorldPivot = cf(-0.003816247,1004.2366,5.894629,1,0,0,0,1,0,0,0,1)
-- ScaleFactor body 0.9500116
local i179 = Instance.new("Part")
i179.Name = "body_geom"
i179.Size = Vector3.new(3.8000464,5.8591375,2.9736004)
i179.CFrame = cf(0.000023161527,1004.22925,5.8999634,1,0,0,0,1,0,0,0,1)
i179:SetAttribute("__mesh", true)
i179.Parent = i178
i178.Parent = i177
i177.Parent = i175
local i180 = Instance.new("Model")
i180.Name = "Alchemy"
i180.WorldPivot = cf(-6.6045165,1002.1052,-0.49592507,-0.00000004371139,0,1,0,1,0,-1,0,-0.00000004371139)
-- ScaleFactor Alchemy 1.0000246
local i181 = Instance.new("Model")
i181.Name = "body"
i181.WorldPivot = cf(-6.6045165,1002.1052,-0.49592507,-0.00000004371139,0,1,0,1,0,-1,0,-0.00000004371139)
-- ScaleFactor body 1.0000246
local i182 = Instance.new("Part")
i182.Name = "body_geom"
i182.Size = Vector3.new(3.1451802,3.6000884,2.233854)
i182.CFrame = cf(-6.6,1002.0999,-0.50000006,-0.00000004371139,0,1,0,1,0,-1,0,-0.00000004371139)
i182:SetAttribute("__mesh", true)
i182.Parent = i181
i181.Parent = i180
i180.Parent = i175
local i184 = Instance.new("Model")
i184.Name = "Shelf"
i184.WorldPivot = cf(7.406958,1002.8778,-0.50621843,-0.00000004371139,0,-1,0,1,0,1,0,-0.00000004371139)
-- ScaleFactor Shelf 0.92857146
local i185 = Instance.new("Model")
i185.Name = "body"
i185.WorldPivot = cf(7.406958,1002.8778,-0.50621843,-0.00000004371139,0,-1,0,1,0,1,0,-0.00000004371139)
-- ScaleFactor body 0.92857146
local i186 = Instance.new("Part")
i186.Name = "body_geom"
i186.Size = Vector3.new(1.9681162,5.1417265,1.3000001)
i186.CFrame = cf(7.4000435,1002.8708,-0.5,-0.00000004371139,0,-1,0,1,0,1,0,-0.00000004371139)
i186:SetAttribute("__mesh", true)
i186.Parent = i185
i185.Parent = i184
i184.Parent = i175
local i187 = Instance.new("Model")
i187.Name = "Coil"
i187.WorldPivot = cf(6.197253,1003.19824,5.5902343,1,0,0,0,1,0,0,0,1)
-- ScaleFactor Coil 0.96044856
local i188 = Instance.new("Model")
i188.Name = "body"
i188.WorldPivot = cf(6.197253,1003.19824,5.5902343,1,0,0,0,1,0,0,0,1)
-- ScaleFactor body 0.96044856
local i189 = Instance.new("Part")
i189.Name = "body_geom"
i189.Size = Vector3.new(2.324724,5.7626915,2.4001176)
i189.CFrame = cf(6.2,1003.1813,5.5999656,1,0,0,0,1,0,0,0,1)
i189:SetAttribute("__mesh", true)
i189.Parent = i188
i188.Parent = i187
i187.Parent = i175
local i191 = Instance.new("Model")
i191.Name = "Cauldron"
i191.WorldPivot = cf(-6.202068,1001.49084,5.397925,1,0,0,0,1,0,0,0,1)
-- ScaleFactor Cauldron 0.8571429
local i192 = Instance.new("Model")
i192.Name = "body"
i192.WorldPivot = cf(-6.202068,1001.49084,5.397925,1,0,0,0,1,0,0,0,1)
-- ScaleFactor body 0.8571429
local i193 = Instance.new("Part")
i193.Name = "body_geom"
i193.Size = Vector3.new(1.8815507,2.4,1.9097358)
i193.CFrame = cf(-6.2,1001.5,5.4000177,1,0,0,0,1,0,0,0,1)
i193:SetAttribute("__mesh", true)
i193.Parent = i192
i192.Parent = i191
i191.Parent = i175
local i195 = Instance.new("Model")
i195.Name = "Candelabrum"
i195.WorldPivot = cf(-3.2043152,1001.9342,3.5956054,1,0,0,0,1,0,0,0,1)
-- ScaleFactor Candelabrum 0.9375459
local i196 = Instance.new("Model")
i196.Name = "body"
i196.WorldPivot = cf(-3.2043152,1001.9342,3.5956054,1,0,0,0,1,0,0,0,1)
-- ScaleFactor body 0.9375459
local i197 = Instance.new("Part")
i197.Name = "body_geom"
i197.Size = Vector3.new(1.4938203,3.2628074,1.5000734)
i197.CFrame = cf(-3.2,1001.9314,3.5999544,1,0,0,0,1,0,0,0,1)
i197:SetAttribute("__mesh", true)
i197.Parent = i196
i196.Parent = i195
i195.Parent = i175
local i199 = Instance.new("Model")
i199.Name = "Candelabrum"
i199.WorldPivot = cf(3.195685,1001.9342,3.5956054,1,0,0,0,1,0,0,0,1)
-- ScaleFactor Candelabrum 0.9375459
local i200 = Instance.new("Model")
i200.Name = "body"
i200.WorldPivot = cf(3.195685,1001.9342,3.5956054,1,0,0,0,1,0,0,0,1)
-- ScaleFactor body 0.9375459
local i201 = Instance.new("Part")
i201.Name = "body_geom"
i201.Size = Vector3.new(1.4938203,3.2628074,1.5000734)
i201.CFrame = cf(3.2,1001.9314,3.5999544,1,0,0,0,1,0,0,0,1)
i201:SetAttribute("__mesh", true)
i201.Parent = i200
i200.Parent = i199
i199.Parent = i175
local i203 = Instance.new("Model")
i203.Name = "Candelabrum"
i203.WorldPivot = cf(-6.804315,1001.9342,-6.4043946,1,0,0,0,1,0,0,0,1)
-- ScaleFactor Candelabrum 0.9375459
local i204 = Instance.new("Model")
i204.Name = "body"
i204.WorldPivot = cf(-6.804315,1001.9342,-6.4043946,1,0,0,0,1,0,0,0,1)
-- ScaleFactor body 0.9375459
local i205 = Instance.new("Part")
i205.Name = "body_geom"
i205.Size = Vector3.new(1.4938203,3.2628074,1.5000734)
i205.CFrame = cf(-6.8,1001.9314,-6.400046,1,0,0,0,1,0,0,0,1)
i205:SetAttribute("__mesh", true)
i205.Parent = i204
i204.Parent = i203
i203.Parent = i175
local i207 = Instance.new("Model")
i207.Name = "Candelabrum"
i207.WorldPivot = cf(6.7956853,1001.9342,-6.4043946,1,0,0,0,1,0,0,0,1)
-- ScaleFactor Candelabrum 0.9375459
local i208 = Instance.new("Model")
i208.Name = "body"
i208.WorldPivot = cf(6.7956853,1001.9342,-6.4043946,1,0,0,0,1,0,0,0,1)
-- ScaleFactor body 0.9375459
local i209 = Instance.new("Part")
i209.Name = "body_geom"
i209.Size = Vector3.new(1.4938203,3.2628074,1.5000734)
i209.CFrame = cf(6.8,1001.9314,-6.400046,1,0,0,0,1,0,0,0,1)
i209:SetAttribute("__mesh", true)
i209.Parent = i208
i208.Parent = i207
i207.Parent = i175
local i211 = Instance.new("Model")
i211.Name = "Web_L"
i211.WorldPivot = cf(-7.60074,1010.209,7.1963253,0.70710677,0,-0.70710677,0,1,0,0.70710677,0,0.70710677)
local i212 = Instance.new("Model")
i212.Name = "body"
i212.WorldPivot = cf(-7.60074,1010.209,7.1963253,0.70710677,0,-0.70710677,0,1,0,0.70710677,0,0.70710677)
local i213 = Instance.new("Part")
i213.Name = "body_geom"
i213.Size = Vector3.new(1.7521302,2.4152977,0.4)
i213.CFrame = cf(-7.5999923,1010.2076,7.2000074,0.70710677,0,-0.70710677,0,1,0,0.70710677,0,0.70710677)
i213:SetAttribute("__mesh", true)
i213.Parent = i212
i212.Parent = i211
i211.Parent = i175
local i214 = Instance.new("Model")
i214.Name = "Web_R"
i214.WorldPivot = cf(7.5963254,1010.209,7.20074,0.70710677,0,0.70710677,0,1,0,-0.70710677,0,0.70710677)
local i215 = Instance.new("Model")
i215.Name = "body"
i215.WorldPivot = cf(7.5963254,1010.209,7.20074,0.70710677,0,0.70710677,0,1,0,-0.70710677,0,0.70710677)
local i216 = Instance.new("Part")
i216.Name = "body_geom"
i216.Size = Vector3.new(1.7521302,2.4152977,0.4)
i216.CFrame = cf(7.6000075,1010.2076,7.199992,0.70710677,0,0.70710677,0,1,0,-0.70710677,0,0.70710677)
i216:SetAttribute("__mesh", true)
i216.Parent = i215
i215.Parent = i214
i214.Parent = i175
local i217 = Instance.new("Part")
i217.Name = "Dais"
i217.Size = Vector3.new(8,1,3)
i217.CFrame = cf(0,1000.8,5.6,1,0,0,0,1,0,0,0,1)
i217:SetAttribute("__mesh", false)
i217.Parent = i175
local i218 = Instance.new("Part")
i218.Name = "DaisStep"
i218.Size = Vector3.new(6,0.5,0.9)
i218.CFrame = cf(0,1000.55,3.65,1,0,0,0,1,0,0,0,1)
i218:SetAttribute("__mesh", false)
i218.Parent = i175
local i219 = Instance.new("Part")
i219.Name = "Carpet"
i219.Size = Vector3.new(3,0.08,11.2)
i219.CFrame = cf(0,1000.34,-2.4,1,0,0,0,1,0,0,0,1)
i219:SetAttribute("__mesh", false)
i219.Parent = i175
i175.PrimaryPart = i176
i175.Parent = store
local i220 = Instance.new("Model")
i220.Name = "Temple_Barracks"
i220.WorldPivot = cf(-0.054555416,384.97543,-1190.5771,1,0,0,0,1,0,0,0,1)
i220:SetAttribute("DoorArch", "-3.6,3.6,8.6,0.5")
i220:SetAttribute("Fit", 1.25)
i220:SetAttribute("RoomRect", "0.1684,0.8346,0.2351,0.7384")
i220:SetAttribute("Yaw", 180.0)
local i221 = Instance.new("Model")
i221.Name = "walls"
i221.WorldPivot = cf(-0.054555416,384.97543,-1190.5771,1,0,0,0,1,0,0,0,1)
local i222 = Instance.new("Part")
i222.Name = "walls_geom"
i222.Size = Vector3.new(25.653057,11.845237,18.881601)
i222.CFrame = cf(-0.027391171,380.86185,-1190.276,1,0,0,0,1,0,0,0,1)
i222:SetAttribute("__mesh", true)
i222.Parent = i221
i221.Parent = i220
local i223 = Instance.new("Model")
i223.Name = "roof"
i223.WorldPivot = cf(-0.054555416,384.97543,-1190.5771,1,0,0,0,1,0,0,0,1)
local i224 = Instance.new("Part")
i224.Name = "roof_geom"
i224.Size = Vector3.new(29.310057,20,24.182278)
i224.CFrame = cf(-0.000000023841835,384.92966,-1190.5245,1,0,0,0,1,0,0,0,1)
i224:SetAttribute("__mesh", true)
i224.Parent = i223
i223.Parent = i220
local i225 = Instance.new("Model")
i225.Name = "door"
i225.WorldPivot = cf(-0.054555416,384.97543,-1190.5771,1,0,0,0,1,0,0,0,1)
local i226 = Instance.new("Part")
i226.Name = "door_geom"
i226.Size = Vector3.new(8.714521,8.767237,7.4086595)
i226.CFrame = cf(-0.038771104,379.31763,-1198.9163,1,0,0,0,1,0,0,0,1)
i226:SetAttribute("__mesh", true)
i226.Parent = i225
i225.Parent = i220
i220.Parent = store
local i227 = Instance.new("Model")
i227.Name = "Temple_Citadel"
i227.WorldPivot = cf(-0.07482386,390.6984,-1190.5475,1,0,0,0,1,0,0,0,1)
i227:SetAttribute("DoorArch", "-5.3,5.3,15,0.5")
i227:SetAttribute("RoofAt", 0.9227819420986187)
i227:SetAttribute("RoomRect", "0.1671,0.8304,0.1803,0.8325")
i227:SetAttribute("Yaw", 0.0)
local i228 = Instance.new("Model")
i228.Name = "keep"
i228.WorldPivot = cf(-0.07482386,390.6984,-1190.5475,1,0,0,0,1,0,0,0,1)
local i229 = Instance.new("Part")
i229.Name = "keep_geom"
i229.Size = Vector3.new(27.958748,35.574585,28)
i229.CFrame = cf(-0.00020885468,390.65012,-1190.527,1,0,0,0,1,0,0,0,1)
i229:SetAttribute("__mesh", true)
i229.Parent = i228
i228.Parent = i227
local i230 = Instance.new("Model")
i230.Name = "door"
i230.WorldPivot = cf(-0.07482386,390.6984,-1190.5475,1,0,0,0,1,0,0,0,1)
local i231 = Instance.new("Part")
i231.Name = "door_geom"
i231.Size = Vector3.new(16.238594,20.714985,5.2086873)
i231.CFrame = cf(0.014765263,385.35794,-1201.042,1,0,0,0,1,0,0,0,1)
i231:SetAttribute("__mesh", true)
i231.Parent = i230
i230.Parent = i227
i227.Parent = store
local i232 = Instance.new("Model")
i232.Name = "Temple_Barracks_Interior"
local i233 = Instance.new("Part")
i233.Name = "Origin"
i233.Size = Vector3.new(0.2,0.2,0.2)
i233.CFrame = cf(0,1000,0,1,0,0,0,1,0,0,0,1)
i233:SetAttribute("__mesh", false)
i233.Parent = i232
local i234 = Instance.new("Model")
i234.Name = "Rack_L"
i234.WorldPivot = cf(-4.205073,1002.2339,4.9956055,1,0,0,0,1,0,0,0,1)
-- ScaleFactor Rack_L 0.9286169
local i235 = Instance.new("Model")
i235.Name = "body"
i235.WorldPivot = cf(-4.205073,1002.2339,4.9956055,1,0,0,0,1,0,0,0,1)
-- ScaleFactor body 0.9286169
local i236 = Instance.new("Part")
i236.Name = "body_geom"
i236.Size = Vector3.new(2.1007085,3.8585312,1.3000636)
i236.CFrame = cf(-4.199987,1002.2292,5.000026,1,0,0,0,1,0,0,0,1)
i236:SetAttribute("__mesh", true)
i236.Parent = i235
i235.Parent = i234
i234.Parent = i232
local i237 = Instance.new("Model")
i237.Name = "Rack_R"
i237.WorldPivot = cf(4.1949267,1002.2339,4.9956055,1,0,0,0,1,0,0,0,1)
-- ScaleFactor Rack_R 0.9286169
local i238 = Instance.new("Model")
i238.Name = "body"
i238.WorldPivot = cf(4.1949267,1002.2339,4.9956055,1,0,0,0,1,0,0,0,1)
-- ScaleFactor body 0.9286169
local i239 = Instance.new("Part")
i239.Name = "body_geom"
i239.Size = Vector3.new(2.1007085,3.8585312,1.3000636)
i239.CFrame = cf(4.2000127,1002.2292,5.000026,1,0,0,0,1,0,0,0,1)
i239:SetAttribute("__mesh", true)
i239.Parent = i238
i238.Parent = i237
i237.Parent = i232
local i240 = Instance.new("Model")
i240.Name = "Gong"
i240.WorldPivot = cf(-0.00361228,1002.06635,4.796094,1,0,0,0,1,0,0,0,1)
-- ScaleFactor Gong 0.900022
local i241 = Instance.new("Model")
i241.Name = "body"
i241.WorldPivot = cf(-0.00361228,1002.06635,4.796094,1,0,0,0,1,0,0,0,1)
-- ScaleFactor body 0.900022
local i242 = Instance.new("Part")
i242.Name = "body_geom"
i242.Size = Vector3.new(3.600088,3.5290377,1.4345733)
i242.CFrame = cf(-0.00000000721775,1002.06445,4.8000493,1,0,0,0,1,0,0,0,1)
i242:SetAttribute("__mesh", true)
i242.Parent = i241
i241.Parent = i240
i240.Parent = i232
local i243 = Instance.new("Model")
i243.Name = "Lantern_L"
i243.WorldPivot = cf(-8.60127,1002.2768,4.896094,1,0,0,0,1,0,0,0,1)
-- ScaleFactor Lantern_L 0.937546
local i244 = Instance.new("Model")
i244.Name = "body"
i244.WorldPivot = cf(-8.60127,1002.2768,4.896094,1,0,0,0,1,0,0,0,1)
-- ScaleFactor body 0.937546
local i245 = Instance.new("Part")
i245.Name = "body_geom"
i245.Size = Vector3.new(1.4968369,3.9460504,1.5000736)
i245.CFrame = cf(-8.6,1002.273,4.899985,1,0,0,0,1,0,0,0,1)
i245:SetAttribute("__mesh", true)
i245.Parent = i244
i244.Parent = i243
i243.Parent = i232
local i247 = Instance.new("Model")
i247.Name = "Lantern_R"
i247.WorldPivot = cf(8.598731,1002.2768,4.896094,1,0,0,0,1,0,0,0,1)
-- ScaleFactor Lantern_R 0.937546
local i248 = Instance.new("Model")
i248.Name = "body"
i248.WorldPivot = cf(8.598731,1002.2768,4.896094,1,0,0,0,1,0,0,0,1)
-- ScaleFactor body 0.937546
local i249 = Instance.new("Part")
i249.Name = "body_geom"
i249.Size = Vector3.new(1.4968369,3.9460504,1.5000736)
i249.CFrame = cf(8.6,1002.273,4.899985,1,0,0,0,1,0,0,0,1)
i249:SetAttribute("__mesh", true)
i249.Parent = i248
i248.Parent = i247
i247.Parent = i232
local i251 = Instance.new("Part")
i251.Name = "Mat"
i251.Size = Vector3.new(3.6,0.12,5.4)
i251.CFrame = cf(-6.4,1000.36,0.2,1,0,0,0,1,0,0,0,1)
i251:SetAttribute("__mesh", false)
i251.Parent = i232
local i252 = Instance.new("Part")
i252.Name = "MatBorder"
i252.Size = Vector3.new(3.9,0.1,5.7)
i252.CFrame = cf(-6.4,1000.33,0.2,1,0,0,0,1,0,0,0,1)
i252:SetAttribute("__mesh", false)
i252.Parent = i232
local i253 = Instance.new("Part")
i253.Name = "Mat"
i253.Size = Vector3.new(3.6,0.12,5.4)
i253.CFrame = cf(6.4,1000.36,0.2,1,0,0,0,1,0,0,0,1)
i253:SetAttribute("__mesh", false)
i253.Parent = i232
local i254 = Instance.new("Part")
i254.Name = "MatBorder"
i254.Size = Vector3.new(3.9,0.1,5.7)
i254.CFrame = cf(6.4,1000.33,0.2,1,0,0,0,1,0,0,0,1)
i254:SetAttribute("__mesh", false)
i254.Parent = i232
local i255 = Instance.new("Part")
i255.Name = "ScreenPanel"
i255.Size = Vector3.new(1.4,4.6,0.12)
i255.CFrame = cf(8.8,1002.6,-5,0.20791166,0,-0.9781476,0,1,0,0.9781476,0,0.20791166)
i255:SetAttribute("__mesh", false)
i255.Parent = i232
local i256 = Instance.new("Part")
i256.Name = "ScreenFrame"
i256.Size = Vector3.new(0.14,4.7,0.18)
i256.CFrame = cf(8.654462,1002.6,-5.6847034,0.20791166,0,-0.9781476,0,1,0,0.9781476,0,0.20791166)
i256:SetAttribute("__mesh", false)
i256.Parent = i232
local i257 = Instance.new("Part")
i257.Name = "ScreenFrame"
i257.Size = Vector3.new(0.14,4.7,0.18)
i257.CFrame = cf(8.9455385,1002.6,-4.3152966,0.20791166,0,-0.9781476,0,1,0,0.9781476,0,0.20791166)
i257:SetAttribute("__mesh", false)
i257.Parent = i232
local i258 = Instance.new("Part")
i258.Name = "ScreenFrame"
i258.Size = Vector3.new(1.5,0.14,0.18)
i258.CFrame = cf(8.8,1004.89996,-5,0.20791166,0,-0.9781476,0,1,0,0.9781476,0,0.20791166)
i258:SetAttribute("__mesh", false)
i258.Parent = i232
local i259 = Instance.new("Part")
i259.Name = "ScreenPanel"
i259.Size = Vector3.new(1.4,4.6,0.12)
i259.CFrame = cf(8.8,1002.6,-3.6000001,-0.20791174,0,-0.9781476,0,1,0,0.9781476,0,-0.20791174)
i259:SetAttribute("__mesh", false)
i259.Parent = i232
local i260 = Instance.new("Part")
i260.Name = "ScreenFrame"
i260.Size = Vector3.new(0.14,4.7,0.18)
i260.CFrame = cf(8.9455385,1002.6,-4.2847033,-0.20791174,0,-0.9781476,0,1,0,0.9781476,0,-0.20791174)
i260:SetAttribute("__mesh", false)
i260.Parent = i232
local i261 = Instance.new("Part")
i261.Name = "ScreenFrame"
i261.Size = Vector3.new(0.14,4.7,0.18)
i261.CFrame = cf(8.654462,1002.6,-2.9152968,-0.20791174,0,-0.9781476,0,1,0,0.9781476,0,-0.20791174)
i261:SetAttribute("__mesh", false)
i261.Parent = i232
local i262 = Instance.new("Part")
i262.Name = "ScreenFrame"
i262.Size = Vector3.new(1.5,0.14,0.18)
i262.CFrame = cf(8.8,1004.89996,-3.6000001,-0.20791174,0,-0.9781476,0,1,0,0.9781476,0,-0.20791174)
i262:SetAttribute("__mesh", false)
i262.Parent = i232
local i263 = Instance.new("Part")
i263.Name = "ScreenPanel"
i263.Size = Vector3.new(1.4,4.6,0.12)
i263.CFrame = cf(8.8,1002.6,-2.2,0.20791166,0,-0.9781476,0,1,0,0.9781476,0,0.20791166)
i263:SetAttribute("__mesh", false)
i263.Parent = i232
local i264 = Instance.new("Part")
i264.Name = "ScreenFrame"
i264.Size = Vector3.new(0.14,4.7,0.18)
i264.CFrame = cf(8.654462,1002.6,-2.8847034,0.20791166,0,-0.9781476,0,1,0,0.9781476,0,0.20791166)
i264:SetAttribute("__mesh", false)
i264.Parent = i232
local i265 = Instance.new("Part")
i265.Name = "ScreenFrame"
i265.Size = Vector3.new(0.14,4.7,0.18)
i265.CFrame = cf(8.9455385,1002.6,-1.5152967,0.20791166,0,-0.9781476,0,1,0,0.9781476,0,0.20791166)
i265:SetAttribute("__mesh", false)
i265.Parent = i232
local i266 = Instance.new("Part")
i266.Name = "ScreenFrame"
i266.Size = Vector3.new(1.5,0.14,0.18)
i266.CFrame = cf(8.8,1004.89996,-2.2,0.20791166,0,-0.9781476,0,1,0,0.9781476,0,0.20791166)
i266:SetAttribute("__mesh", false)
i266.Parent = i232
local i267 = Instance.new("Part")
i267.Name = "ScreenPanel"
i267.Size = Vector3.new(1.4,4.6,0.12)
i267.CFrame = cf(8.8,1002.6,-0.8000002,-0.20791174,0,-0.9781476,0,1,0,0.9781476,0,-0.20791174)
i267:SetAttribute("__mesh", false)
i267.Parent = i232
local i268 = Instance.new("Part")
i268.Name = "ScreenFrame"
i268.Size = Vector3.new(0.14,4.7,0.18)
i268.CFrame = cf(8.9455385,1002.6,-1.4847035,-0.20791174,0,-0.9781476,0,1,0,0.9781476,0,-0.20791174)
i268:SetAttribute("__mesh", false)
i268.Parent = i232
local i269 = Instance.new("Part")
i269.Name = "ScreenFrame"
i269.Size = Vector3.new(0.14,4.7,0.18)
i269.CFrame = cf(8.654462,1002.6,-0.11529684,-0.20791174,0,-0.9781476,0,1,0,0.9781476,0,-0.20791174)
i269:SetAttribute("__mesh", false)
i269.Parent = i232
local i270 = Instance.new("Part")
i270.Name = "ScreenFrame"
i270.Size = Vector3.new(1.5,0.14,0.18)
i270.CFrame = cf(8.8,1004.89996,-0.8000002,-0.20791174,0,-0.9781476,0,1,0,0.9781476,0,-0.20791174)
i270:SetAttribute("__mesh", false)
i270.Parent = i232
i232.PrimaryPart = i233
i232.Parent = store
local i271 = Instance.new("Model")
i271.Name = "Temple_Citadel_Interior"
local i272 = Instance.new("Part")
i272.Name = "Origin"
i272.Size = Vector3.new(0.2,0.2,0.2)
i272.CFrame = cf(0,1000,0,1,0,0,0,1,0,0,0,1)
i272:SetAttribute("__mesh", false)
i272.Parent = i271
local i273 = Instance.new("Model")
i273.Name = "Throne"
i273.WorldPivot = cf(-0.0030975342,1003.25415,7.7938967,1,0,0,0,1,0,0,0,1)
-- ScaleFactor Throne 0.8823653
local i274 = Instance.new("Model")
i274.Name = "body"
i274.WorldPivot = cf(-0.0030975342,1003.25415,7.7938967,1,0,0,0,1,0,0,0,1)
-- ScaleFactor body 0.8823653
local i275 = Instance.new("Part")
i275.Name = "body_geom"
i275.Size = Vector3.new(3.4415522,3.8932,3.000042)
i275.CFrame = cf(-0.000000012805685,1003.24646,7.800036,1,0,0,0,1,0,0,0,1)
i275:SetAttribute("__mesh", true)
i275.Parent = i274
i274.Parent = i273
i273.Parent = i271
local i276 = Instance.new("Model")
i276.Name = "Altar"
i276.WorldPivot = cf(-7.803052,1001.7979,0.0050969124,-0.00000004371139,0,1,0,1,0,-1,0,-0.00000004371139)
-- ScaleFactor Altar 0.9166666
local i277 = Instance.new("Model")
i277.Name = "body"
i277.WorldPivot = cf(-7.803052,1001.7979,0.0050969124,-0.00000004371139,0,1,0,1,0,-1,0,-0.00000004371139)
-- ScaleFactor body 0.9166666
local i278 = Instance.new("Part")
i278.Name = "body_geom"
i278.Size = Vector3.new(3.9120357,2.9884946,2.2)
i278.CFrame = cf(-7.8000307,1001.7942,-0.000000009778887,-0.00000004371139,0,1,0,1,0,-1,0,-0.00000004371139)
i278:SetAttribute("__mesh", true)
i278.Parent = i277
i277.Parent = i276
i276.Parent = i271
local i279 = Instance.new("Model")
i279.Name = "Censer_L"
i279.WorldPivot = cf(-3.2018414,1001.44836,5.2968264,1,0,0,0,1,0,0,0,1)
-- ScaleFactor Censer_L 0.8333333
local i280 = Instance.new("Model")
i280.Name = "body"
i280.WorldPivot = cf(-3.2018414,1001.44836,5.2968264,1,0,0,0,1,0,0,0,1)
-- ScaleFactor body 0.8333333
local i281 = Instance.new("Part")
i281.Name = "body_geom"
i281.Size = Vector3.new(2,2.297013,1.5575695)
i281.CFrame = cf(-3.2000003,1001.4485,5.2999797,1,0,0,0,1,0,0,0,1)
i281:SetAttribute("__mesh", true)
i281.Parent = i280
i280.Parent = i279
i279.Parent = i271
local i283 = Instance.new("Model")
i283.Name = "Censer_R"
i283.WorldPivot = cf(3.1981587,1001.44836,5.2968264,1,0,0,0,1,0,0,0,1)
-- ScaleFactor Censer_R 0.8333333
local i284 = Instance.new("Model")
i284.Name = "body"
i284.WorldPivot = cf(3.1981587,1001.44836,5.2968264,1,0,0,0,1,0,0,0,1)
-- ScaleFactor body 0.8333333
local i285 = Instance.new("Part")
i285.Name = "body_geom"
i285.Size = Vector3.new(2,2.297013,1.5575695)
i285.CFrame = cf(3.1999998,1001.4485,5.2999797,1,0,0,0,1,0,0,0,1)
i285:SetAttribute("__mesh", true)
i285.Parent = i284
i284.Parent = i283
i283.Parent = i271
local i287 = Instance.new("Model")
i287.Name = "Lantern"
i287.WorldPivot = cf(-8.101185,1002.145,7.896338,1,0,0,0,1,0,0,0,1)
-- ScaleFactor Lantern 0.8750429
local i288 = Instance.new("Model")
i288.Name = "body"
i288.WorldPivot = cf(-8.101185,1002.145,7.896338,1,0,0,0,1,0,0,0,1)
-- ScaleFactor body 0.8750429
local i289 = Instance.new("Part")
i289.Name = "body_geom"
i289.Size = Vector3.new(1.3970476,3.6829803,1.4000685)
i289.CFrame = cf(-8.1,1002.1415,7.8999696,1,0,0,0,1,0,0,0,1)
i289:SetAttribute("__mesh", true)
i289.Parent = i288
i288.Parent = i287
i287.Parent = i271
local i291 = Instance.new("Model")
i291.Name = "Lantern"
i291.WorldPivot = cf(8.098816,1002.145,7.896338,1,0,0,0,1,0,0,0,1)
-- ScaleFactor Lantern 0.8750429
local i292 = Instance.new("Model")
i292.Name = "body"
i292.WorldPivot = cf(8.098816,1002.145,7.896338,1,0,0,0,1,0,0,0,1)
-- ScaleFactor body 0.8750429
local i293 = Instance.new("Part")
i293.Name = "body_geom"
i293.Size = Vector3.new(1.3970476,3.6829803,1.4000685)
i293.CFrame = cf(8.1,1002.1415,7.8999696,1,0,0,0,1,0,0,0,1)
i293:SetAttribute("__mesh", true)
i293.Parent = i292
i292.Parent = i291
i291.Parent = i271
local i295 = Instance.new("Model")
i295.Name = "Lantern"
i295.WorldPivot = cf(-8.101185,1002.145,-7.703662,1,0,0,0,1,0,0,0,1)
-- ScaleFactor Lantern 0.8750429
local i296 = Instance.new("Model")
i296.Name = "body"
i296.WorldPivot = cf(-8.101185,1002.145,-7.703662,1,0,0,0,1,0,0,0,1)
-- ScaleFactor body 0.8750429
local i297 = Instance.new("Part")
i297.Name = "body_geom"
i297.Size = Vector3.new(1.3970476,3.6829803,1.4000685)
i297.CFrame = cf(-8.1,1002.1415,-7.7000303,1,0,0,0,1,0,0,0,1)
i297:SetAttribute("__mesh", true)
i297.Parent = i296
i296.Parent = i295
i295.Parent = i271
local i299 = Instance.new("Model")
i299.Name = "Lantern"
i299.WorldPivot = cf(8.098816,1002.145,-7.703662,1,0,0,0,1,0,0,0,1)
-- ScaleFactor Lantern 0.8750429
local i300 = Instance.new("Model")
i300.Name = "body"
i300.WorldPivot = cf(8.098816,1002.145,-7.703662,1,0,0,0,1,0,0,0,1)
-- ScaleFactor body 0.8750429
local i301 = Instance.new("Part")
i301.Name = "body_geom"
i301.Size = Vector3.new(1.3970476,3.6829803,1.4000685)
i301.CFrame = cf(8.1,1002.1415,-7.7000303,1,0,0,0,1,0,0,0,1)
i301:SetAttribute("__mesh", true)
i301.Parent = i300
i300.Parent = i299
i299.Parent = i271
local i303 = Instance.new("Model")
i303.Name = "Gong"
i303.WorldPivot = cf(-7.504459,1001.772,5.299798,0.70710677,0,0.70710677,0,1,0,-0.70710677,0,0.70710677)
-- ScaleFactor Gong 0.75001836
local i304 = Instance.new("Model")
i304.Name = "body"
i304.WorldPivot = cf(-7.504459,1001.772,5.299798,0.70710677,0,0.70710677,0,1,0,-0.70710677,0,0.70710677)
-- ScaleFactor body 0.75001836
local i305 = Instance.new("Part")
i305.Name = "body_geom"
i305.Size = Vector3.new(3.0000734,2.9408648,1.1954778)
i305.CFrame = cf(-7.4999995,1001.7704,5.3,0.70710677,0,0.70710677,0,1,0,-0.70710677,0,0.70710677)
i305:SetAttribute("__mesh", true)
i305.Parent = i304
i304.Parent = i303
i303.Parent = i271
local i306 = Instance.new("Part")
i306.Name = "Dais"
i306.Size = Vector3.new(8,1,3)
i306.CFrame = cf(0,1000.8,7.5,1,0,0,0,1,0,0,0,1)
i306:SetAttribute("__mesh", false)
i306.Parent = i271
local i307 = Instance.new("Part")
i307.Name = "DaisStep"
i307.Size = Vector3.new(6,0.5,0.9)
i307.CFrame = cf(0,1000.55,5.55,1,0,0,0,1,0,0,0,1)
i307:SetAttribute("__mesh", false)
i307.Parent = i271
local i308 = Instance.new("Part")
i308.Name = "Carpet"
i308.Size = Vector3.new(3,0.08,13.6)
i308.CFrame = cf(0,1000.34,-1.6,1,0,0,0,1,0,0,0,1)
i308:SetAttribute("__mesh", false)
i308.Parent = i271
local i309 = Instance.new("Part")
i309.Name = "ScreenPanel"
i309.Size = Vector3.new(1.4,4.6,0.12)
i309.CFrame = cf(8.3,1002.6,-2.1,0.20791166,0,-0.9781476,0,1,0,0.9781476,0,0.20791166)
i309:SetAttribute("__mesh", false)
i309.Parent = i271
local i310 = Instance.new("Part")
i310.Name = "ScreenFrame"
i310.Size = Vector3.new(0.14,4.7,0.18)
i310.CFrame = cf(8.154462,1002.6,-2.7847033,0.20791166,0,-0.9781476,0,1,0,0.9781476,0,0.20791166)
i310:SetAttribute("__mesh", false)
i310.Parent = i271
local i311 = Instance.new("Part")
i311.Name = "ScreenFrame"
i311.Size = Vector3.new(0.14,4.7,0.18)
i311.CFrame = cf(8.4455385,1002.6,-1.4152966,0.20791166,0,-0.9781476,0,1,0,0.9781476,0,0.20791166)
i311:SetAttribute("__mesh", false)
i311.Parent = i271
local i312 = Instance.new("Part")
i312.Name = "ScreenFrame"
i312.Size = Vector3.new(1.5,0.14,0.18)
i312.CFrame = cf(8.3,1004.89996,-2.1,0.20791166,0,-0.9781476,0,1,0,0.9781476,0,0.20791166)
i312:SetAttribute("__mesh", false)
i312.Parent = i271
local i313 = Instance.new("Part")
i313.Name = "ScreenPanel"
i313.Size = Vector3.new(1.4,4.6,0.12)
i313.CFrame = cf(8.3,1002.6,-0.7,-0.20791174,0,-0.9781476,0,1,0,0.9781476,0,-0.20791174)
i313:SetAttribute("__mesh", false)
i313.Parent = i271
local i314 = Instance.new("Part")
i314.Name = "ScreenFrame"
i314.Size = Vector3.new(0.14,4.7,0.18)
i314.CFrame = cf(8.4455385,1002.6,-1.3847034,-0.20791174,0,-0.9781476,0,1,0,0.9781476,0,-0.20791174)
i314:SetAttribute("__mesh", false)
i314.Parent = i271
local i315 = Instance.new("Part")
i315.Name = "ScreenFrame"
i315.Size = Vector3.new(0.14,4.7,0.18)
i315.CFrame = cf(8.154462,1002.6,-0.015296638,-0.20791174,0,-0.9781476,0,1,0,0.9781476,0,-0.20791174)
i315:SetAttribute("__mesh", false)
i315.Parent = i271
local i316 = Instance.new("Part")
i316.Name = "ScreenFrame"
i316.Size = Vector3.new(1.5,0.14,0.18)
i316.CFrame = cf(8.3,1004.89996,-0.7,-0.20791174,0,-0.9781476,0,1,0,0.9781476,0,-0.20791174)
i316:SetAttribute("__mesh", false)
i316.Parent = i271
local i317 = Instance.new("Part")
i317.Name = "ScreenPanel"
i317.Size = Vector3.new(1.4,4.6,0.12)
i317.CFrame = cf(8.3,1002.6,0.7,0.20791166,0,-0.9781476,0,1,0,0.9781476,0,0.20791166)
i317:SetAttribute("__mesh", false)
i317.Parent = i271
local i318 = Instance.new("Part")
i318.Name = "ScreenFrame"
i318.Size = Vector3.new(0.14,4.7,0.18)
i318.CFrame = cf(8.154462,1002.6,0.015296638,0.20791166,0,-0.9781476,0,1,0,0.9781476,0,0.20791166)
i318:SetAttribute("__mesh", false)
i318.Parent = i271
local i319 = Instance.new("Part")
i319.Name = "ScreenFrame"
i319.Size = Vector3.new(0.14,4.7,0.18)
i319.CFrame = cf(8.4455385,1002.6,1.3847034,0.20791166,0,-0.9781476,0,1,0,0.9781476,0,0.20791166)
i319:SetAttribute("__mesh", false)
i319.Parent = i271
local i320 = Instance.new("Part")
i320.Name = "ScreenFrame"
i320.Size = Vector3.new(1.5,0.14,0.18)
i320.CFrame = cf(8.3,1004.89996,0.7,0.20791166,0,-0.9781476,0,1,0,0.9781476,0,0.20791166)
i320:SetAttribute("__mesh", false)
i320.Parent = i271
local i321 = Instance.new("Part")
i321.Name = "ScreenPanel"
i321.Size = Vector3.new(1.4,4.6,0.12)
i321.CFrame = cf(8.3,1002.6,2.1,-0.20791174,0,-0.9781476,0,1,0,0.9781476,0,-0.20791174)
i321:SetAttribute("__mesh", false)
i321.Parent = i271
local i322 = Instance.new("Part")
i322.Name = "ScreenFrame"
i322.Size = Vector3.new(0.14,4.7,0.18)
i322.CFrame = cf(8.4455385,1002.6,1.4152966,-0.20791174,0,-0.9781476,0,1,0,0.9781476,0,-0.20791174)
i322:SetAttribute("__mesh", false)
i322.Parent = i271
local i323 = Instance.new("Part")
i323.Name = "ScreenFrame"
i323.Size = Vector3.new(0.14,4.7,0.18)
i323.CFrame = cf(8.154462,1002.6,2.7847033,-0.20791174,0,-0.9781476,0,1,0,0.9781476,0,-0.20791174)
i323:SetAttribute("__mesh", false)
i323.Parent = i271
local i324 = Instance.new("Part")
i324.Name = "ScreenFrame"
i324.Size = Vector3.new(1.5,0.14,0.18)
i324.CFrame = cf(8.3,1004.89996,2.1,-0.20791174,0,-0.9781476,0,1,0,0.9781476,0,-0.20791174)
i324:SetAttribute("__mesh", false)
i324.Parent = i271
i271.PrimaryPart = i272
i271.Parent = store
local i325 = Instance.new("Model")
i325.Name = "Pirates_Barracks"
i325.WorldPivot = cf(-0.025127888,384.96173,-1190.5651,1,0,0,0,1,0,0,0,1)
i325:SetAttribute("DoorArch", "-4.4,4.4,7.8,0.5")
i325:SetAttribute("Fit", 1.25)
i325:SetAttribute("RoomRect", "0.1596,0.8396,0.2571,0.7435")
i325:SetAttribute("Yaw", 180.0)
local i326 = Instance.new("Model")
i326.Name = "walls"
i326.WorldPivot = cf(-0.025127888,384.96173,-1190.5651,1,0,0,0,1,0,0,0,1)
local i327 = Instance.new("Part")
i327.Name = "walls_geom"
i327.Size = Vector3.new(29.340218,18.595802,23.763277)
i327.CFrame = cf(0.00000016689302,384.22726,-1190.5273,1,0,0,0,1,0,0,0,1)
i327:SetAttribute("__mesh", true)
i327.Parent = i326
i326.Parent = i325
local i328 = Instance.new("Model")
i328.Name = "roof"
i328.WorldPivot = cf(-0.025127888,384.96173,-1190.5651,1,0,0,0,1,0,0,0,1)
local i329 = Instance.new("Part")
i329.Name = "roof_geom"
i329.Size = Vector3.new(27.762817,4.9472227,18.777468)
i329.CFrame = cf(0.044575263,392.45575,-1190.5684,1,0,0,0,1,0,0,0,1)
i329:SetAttribute("__mesh", true)
i329.Parent = i328
i328.Parent = i325
local i330 = Instance.new("Model")
i330.Name = "door"
i330.WorldPivot = cf(-0.025127888,384.96173,-1190.5651,1,0,0,0,1,0,0,0,1)
local i331 = Instance.new("Part")
i331.Name = "door_geom"
i331.Size = Vector3.new(12.200275,8.9363365,1.1709414)
i331.CFrame = cf(0.09679208,379.42502,-1198.5186,1,0,0,0,1,0,0,0,1)
i331:SetAttribute("__mesh", true)
i331.Parent = i330
i330.Parent = i325
i325.Parent = store
local i332 = Instance.new("Model")
i332.Name = "Pirates_Citadel"
i332.WorldPivot = cf(-0.011346817,384.94537,-1190.5532,1,0,0,0,1,0,0,0,1)
i332:SetAttribute("DoorArch", "-4.3,4.3,13.5,0")
i332:SetAttribute("RoofAt", 0.86)
i332:SetAttribute("RoomRect", "0.129,0.871,0.1625,0.8375")
i332:SetAttribute("Yaw", 0.0)
local i333 = Instance.new("Model")
i333.Name = "keep"
i333.WorldPivot = cf(-0.011346817,384.94537,-1190.5532,1,0,0,0,1,0,0,0,1)
local i334 = Instance.new("Part")
i334.Name = "keep_geom"
i334.Size = Vector3.new(28,39.5,27.2)
i334.CFrame = cf(0,384.92,-1190.53,1,0,0,0,1,0,0,0,1)
i334:SetAttribute("__mesh", true)
i334.Parent = i333
local i335 = Instance.new("Part")
i335.Name = "barrels_geom"
i335.Size = Vector3.new(30.7467,8.4369,30.3655)
i335.CFrame = cf(0.0117,369.3885,-1190.5549,1,0,0,0,1,0,0,0,1)
i335:SetAttribute("__mesh", true)
i335.Parent = i333
i333.Parent = i332
local i336 = Instance.new("Part")
i336.Name = "ArchFill_Transom"
i336.Size = Vector3.new(8.8,11.5,0.2)
i336.CFrame = cf(0,384.42,-1203.53,1,0,0,0,1,0,0,0,1)
i336:SetAttribute("__mesh", false)
i336.Parent = i332
local i337 = Instance.new("Part")
i337.Name = "ArchFill_SideL"
i337.Size = Vector3.new(0.2,24.6,8.8)
i337.CFrame = cf(-13,377.87,-1190.53,1,0,0,0,1,0,0,0,1)
i337:SetAttribute("__mesh", false)
i337.Parent = i332
local i338 = Instance.new("Part")
i338.Name = "ArchFill_SideR"
i338.Size = Vector3.new(0.2,24.6,8.8)
i338.CFrame = cf(13,377.87,-1190.53,1,0,0,0,1,0,0,0,1)
i338:SetAttribute("__mesh", false)
i338.Parent = i332
i332.Parent = store
local i339 = Instance.new("Model")
i339.Name = "Pirates_Barracks_Interior"
local i340 = Instance.new("Part")
i340.Name = "Origin"
i340.Size = Vector3.new(0.2,0.2,0.2)
i340.CFrame = cf(0,1000,0,1,0,0,0,1,0,0,0,1)
i340:SetAttribute("__mesh", false)
i340.Parent = i339
local i341 = Instance.new("Model")
i341.Name = "Hammock_L"
i341.WorldPivot = cf(-8.603296,1001.0348,0.6021539,-0.00000004371139,0,1,0,1,0,-1,0,-0.00000004371139)
local i342 = Instance.new("Model")
i342.Name = "body"
i342.WorldPivot = cf(-8.603296,1001.0348,0.6021539,-0.00000004371139,0,1,0,1,0,-1,0,-0.00000004371139)
local i343 = Instance.new("Part")
i343.Name = "body_geom"
i343.Size = Vector3.new(0.8648296,1.4636286,2)
i343.CFrame = cf(-8.6,1001.0318,0.6,-0.00000004371139,0,1,0,1,0,-1,0,-0.00000004371139)
i343:SetAttribute("__mesh", true)
i343.Parent = i342
i342.Parent = i341
i341.Parent = i339
local i344 = Instance.new("Model")
i344.Name = "Hammock_R"
i344.WorldPivot = cf(8.5967045,1001.0348,0.6021539,-0.00000004371139,0,1,0,1,0,-1,0,-0.00000004371139)
local i345 = Instance.new("Model")
i345.Name = "body"
i345.WorldPivot = cf(8.5967045,1001.0348,0.6021539,-0.00000004371139,0,1,0,1,0,-1,0,-0.00000004371139)
local i346 = Instance.new("Part")
i346.Name = "body_geom"
i346.Size = Vector3.new(0.8648296,1.4636286,2)
i346.CFrame = cf(8.6,1001.0318,0.6,-0.00000004371139,0,1,0,1,0,-1,0,-0.00000004371139)
i346:SetAttribute("__mesh", true)
i346.Parent = i345
i345.Parent = i344
i344.Parent = i339
local i347 = Instance.new("Model")
i347.Name = "MapTable"
i347.WorldPivot = cf(-0.003726244,1001.9014,3.4957275,1,0,0,0,1,0,0,0,1)
-- ScaleFactor MapTable 0.9404621
local i348 = Instance.new("Model")
i348.Name = "body"
i348.WorldPivot = cf(-0.003726244,1001.9014,3.4957275,1,0,0,0,1,0,0,0,1)
-- ScaleFactor body 0.9404621
local i349 = Instance.new("Part")
i349.Name = "body_geom"
i349.Size = Vector3.new(4.656742,3.1975713,3.2001567)
i349.CFrame = cf(0.000056969468,1001.89874,3.4999752,1,0,0,0,1,0,0,0,1)
i349:SetAttribute("__mesh", true)
i349.Parent = i348
i348.Parent = i347
i347.Parent = i339
local i351 = Instance.new("Model")
i351.Name = "Barrels_L"
i351.WorldPivot = cf(-8.001395,1001.57385,4.4935303,1,0,0,0,1,0,0,0,1)
local i352 = Instance.new("Model")
i352.Name = "body"
i352.WorldPivot = cf(-8.001395,1001.57385,4.4935303,1,0,0,0,1,0,0,0,1)
local i353 = Instance.new("Part")
i353.Name = "body_geom"
i353.Size = Vector3.new(2.1987524,2.549724,1.9999999)
i353.CFrame = cf(-7.999973,1001.5748,4.5,1,0,0,0,1,0,0,0,1)
i353:SetAttribute("__mesh", true)
i353.Parent = i352
i352.Parent = i351
i351.Parent = i339
local i354 = Instance.new("Model")
i354.Name = "Barrels_R"
i354.WorldPivot = cf(8.001395,1001.57385,4.5064697,-1,0,-0.00000008742278,0,1,0,0.00000008742278,0,-1)
local i355 = Instance.new("Model")
i355.Name = "body"
i355.WorldPivot = cf(8.001395,1001.57385,4.5064697,-1,0,-0.00000008742278,0,1,0,0.00000008742278,0,-1)
local i356 = Instance.new("Part")
i356.Name = "body_geom"
i356.Size = Vector3.new(2.1987524,2.549724,1.9999999)
i356.CFrame = cf(7.999973,1001.5748,4.5,-1,0,-0.00000008742278,0,1,0,0.00000008742278,0,-1)
i356:SetAttribute("__mesh", true)
i356.Parent = i355
i355.Parent = i354
i354.Parent = i339
local i357 = Instance.new("Model")
i357.Name = "Lantern_L"
i357.WorldPivot = cf(-9.003013,1001.9918,-4.498169,1,0,0,0,1,0,0,0,1)
-- ScaleFactor Lantern_L 0.9285714
local i358 = Instance.new("Model")
i358.Name = "body"
i358.WorldPivot = cf(-9.003013,1001.9918,-4.498169,1,0,0,0,1,0,0,0,1)
-- ScaleFactor body 0.9285714
local i359 = Instance.new("Part")
i359.Name = "body_geom"
i359.Size = Vector3.new(0.96250796,3.3785706,1.3)
i359.CFrame = cf(-8.999989,1001.9893,-4.4999824,1,0,0,0,1,0,0,0,1)
i359:SetAttribute("__mesh", true)
i359.Parent = i358
i358.Parent = i357
i357.Parent = i339
local i361 = Instance.new("Model")
i361.Name = "Lantern_R"
i361.WorldPivot = cf(8.996987,1001.9918,-4.498169,1,0,0,0,1,0,0,0,1)
-- ScaleFactor Lantern_R 0.9285714
local i362 = Instance.new("Model")
i362.Name = "body"
i362.WorldPivot = cf(8.996987,1001.9918,-4.498169,1,0,0,0,1,0,0,0,1)
-- ScaleFactor body 0.9285714
local i363 = Instance.new("Part")
i363.Name = "body_geom"
i363.Size = Vector3.new(0.96250796,3.3785706,1.3)
i363.CFrame = cf(9.000011,1001.9893,-4.4999824,1,0,0,0,1,0,0,0,1)
i363:SetAttribute("__mesh", true)
i363.Parent = i362
i362.Parent = i361
i361.Parent = i339
local i365 = Instance.new("Model")
i365.Name = "Cannon"
i365.WorldPivot = cf(-4.6024375,1001.0713,4.2973146,1,0,0,0,1,0,0,0,1)
-- ScaleFactor Cannon 1.0000122
local i366 = Instance.new("Model")
i366.Name = "body"
i366.WorldPivot = cf(-4.6024375,1001.0713,4.2973146,1,0,0,0,1,0,0,0,1)
-- ScaleFactor body 1.0000122
local i367 = Instance.new("Part")
i367.Name = "body_geom"
i367.Size = Vector3.new(0.70905215,1.5372933,2.0000243)
i367.CFrame = cf(-4.6,1001.0686,4.3,1,0,0,0,1,0,0,0,1)
i367:SetAttribute("__mesh", true)
i367.Parent = i366
i366.Parent = i365
i365.Parent = i339
i339.PrimaryPart = i340
i339.Parent = store
local i368 = Instance.new("Model")
i368.Name = "Pirates_Citadel_Interior"
local i369 = Instance.new("Part")
i369.Name = "Origin"
i369.Size = Vector3.new(0.2,0.2,0.2)
i369.CFrame = cf(0,1000,0,1,0,0,0,1,0,0,0,1)
i369:SetAttribute("__mesh", false)
i369.Parent = i368
local i370 = Instance.new("Model")
i370.Name = "Throne"
i370.WorldPivot = cf(-0.0065994263,1003.7068,8.300855,1,0,0,0,1,0,0,0,1)
-- ScaleFactor Throne 0.93752116
local i371 = Instance.new("Model")
i371.Name = "body"
i371.WorldPivot = cf(-0.0065994263,1003.7068,8.300855,1,0,0,0,1,0,0,0,1)
-- ScaleFactor body 0.93752116
local i372 = Instance.new("Part")
i372.Name = "body_geom"
i372.Size = Vector3.new(2.714373,4.7995076,3.000068)
i372.CFrame = cf(-0.000000037252903,1003.6997,8.300054,1,0,0,0,1,0,0,0,1)
i372:SetAttribute("__mesh", true)
i372.Parent = i371
i371.Parent = i370
i370.Parent = i368
local i373 = Instance.new("Model")
i373.Name = "Wheel"
i373.WorldPivot = cf(-9.008048,1002.2527,7.1977396,0.8660254,0,0.5,0,1,0,-0.5,0,0.8660254)
-- ScaleFactor Wheel 0.9375
local i374 = Instance.new("Model")
i374.Name = "body"
i374.WorldPivot = cf(-9.008048,1002.2527,7.1977396,0.8660254,0,0.5,0,1,0,-0.5,0,0.8660254)
-- ScaleFactor body 0.9375
local i375 = Instance.new("Part")
i375.Name = "body_geom"
i375.Size = Vector3.new(3.4213266,3.8934758,1.5)
i375.CFrame = cf(-9.000015,1002.2467,7.1999736,0.8660254,0,0.5,0,1,0,-0.5,0,0.8660254)
i375:SetAttribute("__mesh", true)
i375.Parent = i374
i374.Parent = i373
i373.Parent = i368
local i376 = Instance.new("Model")
i376.Name = "Gold_L"
i376.WorldPivot = cf(-3.6044848,1001.4014,5.596956,0.9396926,0,0.34202012,0,1,0,-0.34202012,0,0.9396926)
-- ScaleFactor Gold_L 0.9166666
local i377 = Instance.new("Model")
i377.Name = "body"
i377.WorldPivot = cf(-3.6044848,1001.4014,5.596956,0.9396926,0,0.34202012,0,1,0,-0.34202012,0,0.9396926)
-- ScaleFactor body 0.9166666
local i378 = Instance.new("Part")
i378.Name = "body_geom"
i378.Size = Vector3.new(2.1708117,2.2,1.7888421)
i378.CFrame = cf(-3.6000354,1001.4,5.5999804,0.9396926,0,0.34202012,0,1,0,-0.34202012,0,0.9396926)
i378:SetAttribute("__mesh", true)
i378.Parent = i377
i377.Parent = i376
i376.Parent = i368
local i380 = Instance.new("Model")
i380.Name = "Gold_R"
i380.WorldPivot = cf(3.598521,1001.4014,5.594785,0.9396926,0,-0.34202012,0,1,0,0.34202012,0,0.9396926)
-- ScaleFactor Gold_R 0.9166666
local i381 = Instance.new("Model")
i381.Name = "body"
i381.WorldPivot = cf(3.598521,1001.4014,5.594785,0.9396926,0,-0.34202012,0,1,0,0.34202012,0,0.9396926)
-- ScaleFactor body 0.9166666
local i382 = Instance.new("Part")
i382.Name = "body_geom"
i382.Size = Vector3.new(2.1708117,2.2,1.7888421)
i382.CFrame = cf(3.5999854,1001.4,5.599962,0.9396926,0,-0.34202012,0,1,0,0.34202012,0,0.9396926)
i382:SetAttribute("__mesh", true)
i382.Parent = i381
i381.Parent = i380
i380.Parent = i368
local i384 = Instance.new("Model")
i384.Name = "MapTable"
i384.WorldPivot = cf(8.604273,1001.9014,-0.0037262437,-0.00000004371139,0,-1,0,1,0,1,0,-0.00000004371139)
-- ScaleFactor MapTable 0.9404621
local i385 = Instance.new("Model")
i385.Name = "body"
i385.WorldPivot = cf(8.604273,1001.9014,-0.0037262437,-0.00000004371139,0,-1,0,1,0,1,0,-0.00000004371139)
-- ScaleFactor body 0.9404621
local i386 = Instance.new("Part")
i386.Name = "body_geom"
i386.Size = Vector3.new(4.656742,3.1975713,3.2001567)
i386.CFrame = cf(8.600025,1001.89874,0.000056969468,-0.00000004371139,0,-1,0,1,0,1,0,-0.00000004371139)
i386:SetAttribute("__mesh", true)
i386.Parent = i385
i385.Parent = i384
i384.Parent = i368
local i387 = Instance.new("Model")
i387.Name = "Barrels"
i387.WorldPivot = cf(-9.20647,1001.57385,-7.3986044,-0.00000004371139,0,1,0,1,0,-1,0,-0.00000004371139)
local i388 = Instance.new("Model")
i388.Name = "body"
i388.WorldPivot = cf(-9.20647,1001.57385,-7.3986044,-0.00000004371139,0,1,0,1,0,-1,0,-0.00000004371139)
local i389 = Instance.new("Part")
i389.Name = "body_geom"
i389.Size = Vector3.new(2.1987524,2.549724,1.9999999)
i389.CFrame = cf(-9.2,1001.5748,-7.400027,-0.00000004371139,0,1,0,1,0,-1,0,-0.00000004371139)
i389:SetAttribute("__mesh", true)
i389.Parent = i388
i388.Parent = i387
i387.Parent = i368
local i390 = Instance.new("Model")
i390.Name = "Lantern"
i390.WorldPivot = cf(-10.003013,1001.9918,8.401831,1,0,0,0,1,0,0,0,1)
-- ScaleFactor Lantern 0.9285714
local i391 = Instance.new("Model")
i391.Name = "body"
i391.WorldPivot = cf(-10.003013,1001.9918,8.401831,1,0,0,0,1,0,0,0,1)
-- ScaleFactor body 0.9285714
local i392 = Instance.new("Part")
i392.Name = "body_geom"
i392.Size = Vector3.new(0.96250796,3.3785706,1.3)
i392.CFrame = cf(-9.999989,1001.9893,8.400017,1,0,0,0,1,0,0,0,1)
i392:SetAttribute("__mesh", true)
i392.Parent = i391
i391.Parent = i390
i390.Parent = i368
local i394 = Instance.new("Model")
i394.Name = "Lantern"
i394.WorldPivot = cf(9.996987,1001.9918,8.401831,1,0,0,0,1,0,0,0,1)
-- ScaleFactor Lantern 0.9285714
local i395 = Instance.new("Model")
i395.Name = "body"
i395.WorldPivot = cf(9.996987,1001.9918,8.401831,1,0,0,0,1,0,0,0,1)
-- ScaleFactor body 0.9285714
local i396 = Instance.new("Part")
i396.Name = "body_geom"
i396.Size = Vector3.new(0.96250796,3.3785706,1.3)
i396.CFrame = cf(10.000011,1001.9893,8.400017,1,0,0,0,1,0,0,0,1)
i396:SetAttribute("__mesh", true)
i396.Parent = i395
i395.Parent = i394
i394.Parent = i368
local i398 = Instance.new("Model")
i398.Name = "Lantern"
i398.WorldPivot = cf(-10.003013,1001.9918,-8.198169,1,0,0,0,1,0,0,0,1)
-- ScaleFactor Lantern 0.9285714
local i399 = Instance.new("Model")
i399.Name = "body"
i399.WorldPivot = cf(-10.003013,1001.9918,-8.198169,1,0,0,0,1,0,0,0,1)
-- ScaleFactor body 0.9285714
local i400 = Instance.new("Part")
i400.Name = "body_geom"
i400.Size = Vector3.new(0.96250796,3.3785706,1.3)
i400.CFrame = cf(-9.999989,1001.9893,-8.199983,1,0,0,0,1,0,0,0,1)
i400:SetAttribute("__mesh", true)
i400.Parent = i399
i399.Parent = i398
i398.Parent = i368
local i402 = Instance.new("Model")
i402.Name = "Lantern"
i402.WorldPivot = cf(9.996987,1001.9918,-8.198169,1,0,0,0,1,0,0,0,1)
-- ScaleFactor Lantern 0.9285714
local i403 = Instance.new("Model")
i403.Name = "body"
i403.WorldPivot = cf(9.996987,1001.9918,-8.198169,1,0,0,0,1,0,0,0,1)
-- ScaleFactor body 0.9285714
local i404 = Instance.new("Part")
i404.Name = "body_geom"
i404.Size = Vector3.new(0.96250796,3.3785706,1.3)
i404.CFrame = cf(10.000011,1001.9893,-8.199983,1,0,0,0,1,0,0,0,1)
i404:SetAttribute("__mesh", true)
i404.Parent = i403
i403.Parent = i402
i402.Parent = i368
local i406 = Instance.new("Part")
i406.Name = "Dais"
i406.Size = Vector3.new(8,1,3)
i406.CFrame = cf(0,1000.8,8,1,0,0,0,1,0,0,0,1)
i406:SetAttribute("__mesh", false)
i406.Parent = i368
local i407 = Instance.new("Part")
i407.Name = "DaisStep"
i407.Size = Vector3.new(6,0.5,0.9)
i407.CFrame = cf(0,1000.55,6.05,1,0,0,0,1,0,0,0,1)
i407:SetAttribute("__mesh", false)
i407.Parent = i368
local i408 = Instance.new("Part")
i408.Name = "Carpet"
i408.Size = Vector3.new(3,0.08,14.6)
i408.CFrame = cf(0,1000.34,-1.6,1,0,0,0,1,0,0,0,1)
i408:SetAttribute("__mesh", false)
i408.Parent = i368
i368.PrimaryPart = i369
i368.Parent = store
end