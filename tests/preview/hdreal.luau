-- Габариты настоящих шаблонов из assets/HDModels.rbxm (детали как коробки, пивоты, атрибуты). Файл сгенерирован из выгрузки Studio.
-- Нужен сценарию hdreal в driver.luau: проверка, что комната, мебель и дверь встают внутрь оболочки.
return function(store)
local function cf(...) return CFrame.new(...) end
local i1 = Instance.new("Model")
i1.Name = "Kingdom_Barracks_Interior"
i1.WorldPivot = cf(0,0,0,1,0,0,0,1,0,0,0,1)
local i2 = Instance.new("Model")
i2.Name = "Bunk_L"
i2.WorldPivot = cf(-9.302549,1.9357795,-4.5952616,-0.00000004371139,0,1,0,1,0,-1,0,-0.00000004371139)
-- ScaleFactor Bunk_L 1.5197092
local i3 = Instance.new("Model")
i3.Name = "body"
i3.WorldPivot = cf(-9.302549,1.9357795,-4.5952616,-0.000000013909066,0,0.99999976,0,1,0,-1,0,-0.000000073513704)
-- ScaleFactor body 1.5197092
local i4 = Instance.new("Part")
i4.Name = "body_geom"
i4.Size = Vector3.new(3.799273,3.2632256,2.800001)
i4.CFrame = cf(-9.299999,1.9316127,-4.6003633,-0.000000013909066,0,0.99999976,0,1,0,-1,0,-0.000000073513704)
i4:SetAttribute("__mesh", true)
i4.Parent = i3
i3.Parent = i2
i2.Parent = i1
local i5 = Instance.new("Model")
i5.Name = "Hearth"
i5.WorldPivot = cf(-0.0051140925,2.5841799,5.153927,1,0,0,0,1,0,0,0,1)
-- ScaleFactor Hearth 1.7733337
local i6 = Instance.new("Model")
i6.Name = "body"
i6.WorldPivot = cf(-0.0051140925,2.5841799,5.153927,1,0,0.000000029802322,0,1,0,0.000000029802322,0,0.99999976)
-- ScaleFactor body 1.7733337
local i7 = Instance.new("Part")
i7.Name = "body_geom"
i7.Size = Vector3.new(3.0549998,4.5620146,2.6600008)
i7.CFrame = cf(0.000000044237822,2.5810072,5.17,1,0,0.000000029802322,0,1,0,0.000000029802322,0,0.99999976)
i7:SetAttribute("__mesh", true)
i7.Parent = i6
i6.Parent = i5
local i8 = Instance.new("Part")
i8.Name = "FirePoint"
i8.Size = Vector3.new(0.4,0.4,0.4)
i8.CFrame = cf(0,1.3036432,5.037,1,0,0,0,1,0,0,0,1)
i8:SetAttribute("__mesh", false)
i8.Parent = i5
i5.Parent = i1
local i11 = Instance.new("Model")
i11.Name = "WeaponRack"
i11.WorldPivot = cf(-3.1040587,2.226972,5.788122,1,0,0.00000017484555,0,1,0,-0.00000017484555,0,1)
-- ScaleFactor WeaponRack 1.4000002
local i12 = Instance.new("Model")
i12.Name = "body"
i12.WorldPivot = cf(-3.1040587,2.226972,5.788122,1,0,0.00000020464783,0,1,0,-0.00000014504323,0,0.99999976)
-- ScaleFactor body 1.4000002
local i13 = Instance.new("Part")
i13.Name = "body_geom"
i13.Size = Vector3.new(2.6121886,3.8774612,1.4000001)
i13.CFrame = cf(-3.1,2.2387307,5.7999997,1,0,0.00000020464783,0,1,0,-0.00000014504323,0,0.99999976)
i13:SetAttribute("__mesh", true)
i13.Parent = i12
i12.Parent = i11
i11.Parent = i1
local i14 = Instance.new("Model")
i14.Name = "Mannequin"
i14.WorldPivot = cf(2.9899168,2.705358,5.6921873,1,0,0.00000017484555,0,1,0,-0.00000017484555,0,1)
-- ScaleFactor Mannequin 1.6000003
local i15 = Instance.new("Model")
i15.Name = "body"
i15.WorldPivot = cf(2.9899168,2.705358,5.6921873,1,0,0.00000020464783,0,1,0,-0.00000014504323,0,0.99999976)
-- ScaleFactor body 1.6000003
local i16 = Instance.new("Part")
i16.Name = "body_geom"
i16.Size = Vector3.new(2.1569164,4.7921677,1.6000003)
i16.CFrame = cf(2.9999998,2.6960838,5.7,1,0,0.00000020464783,0,1,0,-0.00000014504323,0,0.99999976)
i16:SetAttribute("__mesh", true)
i16.Parent = i15
i15.Parent = i14
i14.Parent = i1
local i17 = Instance.new("Model")
i17.Name = "Chest"
i17.WorldPivot = cf(10.221207,1.1014743,6.0211887,-0.00000004371139,0,-1,0,1,0,1,0,-0.00000004371139)
-- ScaleFactor Chest 1.0666667
local i18 = Instance.new("Model")
i18.Name = "body"
i18.WorldPivot = cf(10.221207,1.1014743,6.0211887,-0.00000007351371,0,-0.99999976,0,1,0,1,0,-0.000000013909055)
-- ScaleFactor body 1.0666667
local i19 = Instance.new("Part")
i19.Name = "body_geom"
i19.Size = Vector3.new(0.95845455,1.6000001,0.95672727)
i19.CFrame = cf(10.221609,1.1000922,6.020799,-0.00000007351371,0,-0.99999976,0,1,0,1,0,-0.000000013909055)
i19:SetAttribute("__mesh", true)
i19.Parent = i18
i18.Parent = i17
i17.Parent = i1
local i20 = Instance.new("Model")
i20.Name = "Bunk_R"
i20.WorldPivot = cf(9.297448,1.9357795,1.6051016,-0.00000004371139,0,1,0,1,0,-1,0,-0.00000004371139)
-- ScaleFactor Bunk_R 1.5197092
local i21 = Instance.new("Model")
i21.Name = "body"
i21.WorldPivot = cf(9.297448,1.9357795,1.6051016,-0.000000013909066,0,0.99999976,0,1,0,-1,0,-0.000000073513704)
-- ScaleFactor body 1.5197092
local i22 = Instance.new("Part")
i22.Name = "body_geom"
i22.Size = Vector3.new(3.799273,3.2632256,2.800001)
i22.CFrame = cf(9.299999,1.9316127,1.5999999,-0.000000013909066,0,0.99999976,0,1,0,-1,0,-0.000000073513704)
i22:SetAttribute("__mesh", true)
i22.Parent = i21
i21.Parent = i20
i20.Parent = i1
local i23 = Instance.new("Model")
i23.Name = "Table"
i23.WorldPivot = cf(-0.003104806,1.408115,1.995724,1,0,0,0,1,0,0,0,1)
-- ScaleFactor Table 0.89244646
local i24 = Instance.new("Model")
i24.Name = "body"
i24.WorldPivot = cf(-0.003104806,1.408115,1.995724,1,0,0.000000029802322,0,1,0,0.000000029802322,0,0.99999976)
-- ScaleFactor body 0.89244646
local i25 = Instance.new("Part")
i25.Name = "body_geom"
i25.Size = Vector3.new(3.4779253,2.231116,2.5500007)
i25.CFrame = cf(0.000000018859282,1.415558,2,1,0,0.000000029802322,0,1,0,0.000000029802322,0,0.99999976)
i25:SetAttribute("__mesh", true)
i25.Parent = i24
i24.Parent = i23
i23.Parent = i1
local i26 = Instance.new("Model")
i26.Name = "Barrel"
i26.WorldPivot = cf(-6.6938353,1.12635,5.5050354,-0.00000004371139,0,1,0,1,0,-1,0,-0.00000004371139)
local i27 = Instance.new("Model")
i27.Name = "body"
i27.WorldPivot = cf(-6.6938353,1.12635,5.5050354,-0.000000013909066,0,0.99999976,0,1,0,-1,0,-0.000000073513704)
local i28 = Instance.new("Part")
i28.Name = "body_geom"
i28.Size = Vector3.new(2,1.6387575,1.3396857)
i28.CFrame = cf(-6.7,1.1193787,5.5,-0.000000013909066,0,0.99999976,0,1,0,-1,0,-0.000000073513704)
i28:SetAttribute("__mesh", true)
i28.Parent = i27
i27.Parent = i26
i26.Parent = i1
local i29 = Instance.new("Model")
i29.Name = "Bunk_3"
i29.WorldPivot = cf(-9.302549,1.9357795,-0.5948983,-0.00000004371139,0,1,0,1,0,-1,0,-0.00000004371139)
-- ScaleFactor Bunk_3 1.5197092
local i30 = Instance.new("Model")
i30.Name = "body"
i30.WorldPivot = cf(-9.302549,1.9357795,-0.5948983,-0.000000013909066,0,0.99999976,0,1,0,-1,0,-0.000000073513704)
-- ScaleFactor body 1.5197092
local i31 = Instance.new("Part")
i31.Name = "body_geom"
i31.Size = Vector3.new(3.799273,3.2632256,2.800001)
i31.CFrame = cf(-9.299999,1.9316127,-0.59999996,-0.000000013909066,0,0.99999976,0,1,0,-1,0,-0.000000073513704)
i31:SetAttribute("__mesh", true)
i31.Parent = i30
i30.Parent = i29
i29.Parent = i1
local i32 = Instance.new("Model")
i32.Name = "Bunk_4"
i32.WorldPivot = cf(-9.302549,1.9357795,4.605465,-0.00000004371139,0,1,0,1,0,-1,0,-0.00000004371139)
-- ScaleFactor Bunk_4 1.5197092
local i33 = Instance.new("Model")
i33.Name = "body"
i33.WorldPivot = cf(-9.302549,1.9357795,4.605465,-0.000000013909066,0,0.99999976,0,1,0,-1,0,-0.000000073513704)
-- ScaleFactor body 1.5197092
local i34 = Instance.new("Part")
i34.Name = "body_geom"
i34.Size = Vector3.new(3.799273,3.2632256,2.800001)
i34.CFrame = cf(-9.299999,1.9316127,4.6003633,-0.000000013909066,0,0.99999976,0,1,0,-1,0,-0.000000073513704)
i34:SetAttribute("__mesh", true)
i34.Parent = i33
i33.Parent = i32
i32.Parent = i1
local i35 = Instance.new("Model")
i35.Name = "Bunk_5"
i35.WorldPivot = cf(-6.102548,1.9357795,-4.5952616,-0.00000004371139,0,1,0,1,0,-1,0,-0.00000004371139)
-- ScaleFactor Bunk_5 1.5197092
local i36 = Instance.new("Model")
i36.Name = "body"
i36.WorldPivot = cf(-6.102548,1.9357795,-4.5952616,-0.000000013909066,0,0.99999976,0,1,0,-1,0,-0.000000073513704)
-- ScaleFactor body 1.5197092
local i37 = Instance.new("Part")
i37.Name = "body_geom"
i37.Size = Vector3.new(3.799273,3.2632256,2.800001)
i37.CFrame = cf(-6.099998,1.9316127,-4.6003633,-0.000000013909066,0,0.99999976,0,1,0,-1,0,-0.000000073513704)
i37:SetAttribute("__mesh", true)
i37.Parent = i36
i36.Parent = i35
i35.Parent = i1
local i38 = Instance.new("Model")
i38.Name = "Bunk_6"
i38.WorldPivot = cf(9.297449,1.9357795,-4.5952616,-0.00000004371139,0,1,0,1,0,-1,0,-0.00000004371139)
-- ScaleFactor Bunk_6 1.5197092
local i39 = Instance.new("Model")
i39.Name = "body"
i39.WorldPivot = cf(9.297449,1.9357795,-4.5952616,-0.000000013909066,0,0.99999976,0,1,0,-1,0,-0.000000073513704)
-- ScaleFactor body 1.5197092
local i40 = Instance.new("Part")
i40.Name = "body_geom"
i40.Size = Vector3.new(3.799273,3.2632256,2.800001)
i40.CFrame = cf(9.299999,1.9316127,-4.6003633,-0.000000013909066,0,0.99999976,0,1,0,-1,0,-0.000000073513704)
i40:SetAttribute("__mesh", true)
i40.Parent = i39
i39.Parent = i38
i38.Parent = i1
i1.Parent = store
local i41 = Instance.new("Model")
i41.Name = "Kingdom_Barracks"
i41.WorldPivot = cf(-0.05435705,384.96826,-1190.5548,1,0,0,0,1,0,0,0,1)
i41:SetAttribute("DoorArch", "-3.3,3.3,7.5,0.5")
i41:SetAttribute("Fit", 1.25)
i41:SetAttribute("RoomRect", "0.1333,0.8667,0.1896,0.8293")
i41:SetAttribute("Yaw", 180.0)
local i42 = Instance.new("Model")
i42.Name = "walls"
i42.WorldPivot = cf(-0.05435705,384.96826,-1190.5548,1,0,0,0,1,0,0,0,1)
local i43 = Instance.new("Part")
i43.Name = "walls_geom"
i43.Size = Vector3.new(21.845512,20,15.482294)
i43.CFrame = cf(0,384.92932,-1190.527,1,0,0,0,1,0,0,0,1)
i43:SetAttribute("__mesh", true)
i43.Parent = i42
i42.Parent = i41
local i44 = Instance.new("Model")
i44.Name = "roof"
i44.WorldPivot = cf(-0.05435705,384.96826,-1190.5548,1,0,0,0,1,0,0,0,1)
local i45 = Instance.new("Part")
i45.Name = "roof_geom"
i45.Size = Vector3.new(20.078121,5.9749556,13.181137)
i45.CFrame = cf(-0.079396725,390.54617,-1190.5123,1,0,0,0,1,0,0,0,1)
i45:SetAttribute("__mesh", true)
i45.Parent = i44
i44.Parent = i41
local i46 = Instance.new("Model")
i46.Name = "door"
i46.WorldPivot = cf(-0.05435705,384.96826,-1190.5548,1,0,0,0,1,0,0,0,1)
local i47 = Instance.new("Part")
i47.Name = "door_geom"
i47.Size = Vector3.new(7.01337,7.056371,1.814167)
i47.CFrame = cf(-0.025453806,378.74435,-1196.3613,1,0,0,0,1,0,0,0,1)
i47:SetAttribute("__mesh", true)
i47.Parent = i46
i46.Parent = i41
i41.Parent = store
local i48 = Instance.new("Model")
i48.Name = "Kingdom_Citadel"
i48.WorldPivot = cf(-0.051308632,389.69897,-1190.5508,1,0,0,0,1,0,0,0,1)
i48:SetAttribute("DoorArch", "-4,4,11,0.5")
i48:SetAttribute("RoofAt", 1.0)
i48:SetAttribute("RoomRect", "0.093,0.907,0.1179,0.8854")
i48:SetAttribute("Yaw", 0.0)
local i49 = Instance.new("Model")
i49.Name = "keep"
i49.WorldPivot = cf(-0.051308632,389.69897,-1190.5508,1,0,0,0,1,0,0,0,1)
local i50 = Instance.new("Part")
i50.Name = "keep_geom"
i50.Size = Vector3.new(28,33.401638,27.00132)
i50.CFrame = cf(0,389.64023,-1190.5262,1,0,0,0,1,0,0,0,1)
i50:SetAttribute("__mesh", true)
i50.Parent = i49
i49.Parent = i48
local i51 = Instance.new("Model")
i51.Name = "door"
i51.WorldPivot = cf(-0.051308632,389.69897,-1190.5508,1,0,0,0,1,0,0,0,1)
local i52 = Instance.new("Part")
i52.Name = "door_geom"
i52.Size = Vector3.new(15.680882,20.804386,3.345432)
i52.CFrame = cf(-0.011277199,383.37796,-1201.1082,1,0,0,0,1,0,0,0,1)
i52:SetAttribute("__mesh", true)
i52.Parent = i51
i51.Parent = i48
local i53 = Instance.new("Part")
i53.Name = "ArchFill_Transom"
i53.Size = Vector3.new(14.931764,7.8588233,0.29470587)
i53.CFrame = cf(-0.0000023320317,389.64023,-1201.283,1,0,0,0,1,0,0,0,1)
i53:SetAttribute("__mesh", false)
i53.Parent = i48
local i54 = Instance.new("Part")
i54.Name = "ArchFill_PostL"
i54.Size = Vector3.new(3.5364704,12.770588,0.49117646)
i54.CFrame = cf(-5.697649,379.3255,-1201.283,1,0,0,0,1,0,0,0,1)
i54:SetAttribute("__mesh", false)
i54.Parent = i48
local i55 = Instance.new("Part")
i55.Name = "ArchFill_PostR"
i55.Size = Vector3.new(3.5364704,12.770588,0.49117646)
i55.CFrame = cf(5.697644,379.3255,-1201.283,1,0,0,0,1,0,0,0,1)
i55:SetAttribute("__mesh", false)
i55.Parent = i48
local i56 = Instance.new("Part")
i56.Name = "ArchFill_Lintel"
i56.Size = Vector3.new(14.931764,0.8841176,0.58941174)
i56.CFrame = cf(-0.0000023320317,386.1529,-1201.3812,1,0,0,0,1,0,0,0,1)
i56:SetAttribute("__mesh", false)
i56.Parent = i48
i48.Parent = store
local i57 = Instance.new("Model")
i57.Name = "Kingdom_Citadel_Interior"
i57.WorldPivot = cf(0,1000,0,1,0,0,0,1,0,0,0,1)
local i58 = Instance.new("Model")
i58.Name = "Throne"
i58.WorldPivot = cf(-0.0049937963,1003.9278,8.096949,1,0,0,0,1,0,0,0,1)
-- ScaleFactor Throne 1.000049
local i59 = Instance.new("Model")
i59.Name = "body"
i59.WorldPivot = cf(-0.0049937963,1003.9278,8.096949,1,0,0,0,1,0,0,0,1)
-- ScaleFactor body 1.000049
local i60 = Instance.new("Part")
i60.Name = "body_geom"
i60.Size = Vector3.new(3.2068894,4.8477106,3.2001567)
i60.CFrame = cf(0.0000000060535967,1003.9238,8.1,1,0,0,0,1,0,0,0,1)
i60:SetAttribute("__mesh", true)
i60.Parent = i59
i59.Parent = i58
i58.Parent = i57
local i61 = Instance.new("Model")
i61.Name = "Banner_L"
i61.WorldPivot = cf(-7.603446,1002.0006,8.995728,1,0,0,0,1,0,0,0,1)
-- ScaleFactor Banner_L 1.0000247
local i62 = Instance.new("Model")
i62.Name = "body"
i62.WorldPivot = cf(-7.603446,1002.0006,8.995728,1,0,0,0,1,0,0,0,1)
-- ScaleFactor body 1.0000247
local i63 = Instance.new("Part")
i63.Name = "body_geom"
i63.Size = Vector3.new(1.463776,3.3916914,1.2000295)
i63.CFrame = cf(-7.600001,1001.9958,9,1,0,0,0,1,0,0,0,1)
i63:SetAttribute("__mesh", true)
i63.Parent = i62
i62.Parent = i61
i61.Parent = i57
local i64 = Instance.new("Model")
i64.Name = "Banner_R"
i64.WorldPivot = cf(7.596554,1002.0006,8.995728,1,0,0,0,1,0,0,0,1)
-- ScaleFactor Banner_R 1.0000247
local i65 = Instance.new("Model")
i65.Name = "body"
i65.WorldPivot = cf(7.596554,1002.0006,8.995728,1,0,0,0,1,0,0,0,1)
-- ScaleFactor body 1.0000247
local i66 = Instance.new("Part")
i66.Name = "body_geom"
i66.Size = Vector3.new(1.463776,3.3916914,1.2000295)
i66.CFrame = cf(7.599999,1001.9958,9,1,0,0,0,1,0,0,0,1)
i66:SetAttribute("__mesh", true)
i66.Parent = i65
i65.Parent = i64
i64.Parent = i57
local i67 = Instance.new("Model")
i67.Name = "Banner_SL"
i67.WorldPivot = cf(-10.195727,1002.0006,-1.8034458,-0.00000004371139,0,-1,0,1,0,1,0,-0.00000004371139)
-- ScaleFactor Banner_SL 1.0000247
local i68 = Instance.new("Model")
i68.Name = "body"
i68.WorldPivot = cf(-10.195727,1002.0006,-1.8034458,-0.00000004371139,0,-1,0,1,0,1,0,-0.00000004371139)
-- ScaleFactor body 1.0000247
local i69 = Instance.new("Part")
i69.Name = "body_geom"
i69.Size = Vector3.new(1.463776,3.3916914,1.2000295)
i69.CFrame = cf(-10.2,1001.9958,-1.8000004,-0.00000004371139,0,-1,0,1,0,1,0,-0.00000004371139)
i69:SetAttribute("__mesh", true)
i69.Parent = i68
i68.Parent = i67
i67.Parent = i57
local i70 = Instance.new("Model")
i70.Name = "Banner_SR"
i70.WorldPivot = cf(10.195727,1002.0006,-1.7965541,-0.00000004371139,0,1,0,1,0,-1,0,-0.00000004371139)
-- ScaleFactor Banner_SR 1.0000247
local i71 = Instance.new("Model")
i71.Name = "body"
i71.WorldPivot = cf(10.195727,1002.0006,-1.7965541,-0.00000004371139,0,1,0,1,0,-1,0,-0.00000004371139)
-- ScaleFactor body 1.0000247
local i72 = Instance.new("Part")
i72.Name = "body_geom"
i72.Size = Vector3.new(1.463776,3.3916914,1.2000295)
i72.CFrame = cf(10.2,1001.9958,-1.7999995,-0.00000004371139,0,1,0,1,0,-1,0,-0.00000004371139)
i72:SetAttribute("__mesh", true)
i72.Parent = i71
i71.Parent = i70
i70.Parent = i57
local i73 = Instance.new("Model")
i73.Name = "Brazier"
i73.WorldPivot = cf(-3.6015317,1001.8562,4.296582,1,0,0,0,1,0,0,0,1)
local i74 = Instance.new("Model")
i74.Name = "body"
i74.WorldPivot = cf(-3.6015317,1001.8562,4.296582,1,0,0,0,1,0,0,0,1)
local i75 = Instance.new("Part")
i75.Name = "body_geom"
i75.Size = Vector3.new(2.1870725,3.1071963,2.2)
i75.CFrame = cf(-3.6,1001.85364,4.3,1,0,0,0,1,0,0,0,1)
i75:SetAttribute("__mesh", true)
i75.Parent = i74
i74.Parent = i73
i73.Parent = i57
local i77 = Instance.new("Model")
i77.Name = "Brazier"
i77.WorldPivot = cf(3.598468,1001.8562,4.296582,1,0,0,0,1,0,0,0,1)
local i78 = Instance.new("Model")
i78.Name = "body"
i78.WorldPivot = cf(3.598468,1001.8562,4.296582,1,0,0,0,1,0,0,0,1)
local i79 = Instance.new("Part")
i79.Name = "body_geom"
i79.Size = Vector3.new(2.1870725,3.1071963,2.2)
i79.CFrame = cf(3.6,1001.85364,4.3,1,0,0,0,1,0,0,0,1)
i79:SetAttribute("__mesh", true)
i79.Parent = i78
i78.Parent = i77
i77.Parent = i57
local i81 = Instance.new("Model")
i81.Name = "Candelabrum"
i81.WorldPivot = cf(-9.903427,1002.1929,-8.407934,1,0,0,0,1,0,0,0,1)
-- ScaleFactor Candelabrum 1.000049
local i82 = Instance.new("Model")
i82.Name = "body"
i82.WorldPivot = cf(-9.903427,1002.1929,-8.407934,1,0,0,0,1,0,0,0,1)
-- ScaleFactor body 1.000049
local i83 = Instance.new("Part")
i83.Name = "body_geom"
i83.Size = Vector3.new(1.6000785,3.774905,1.5775821)
i83.CFrame = cf(-9.9,1002.18744,-8.4,1,0,0,0,1,0,0,0,1)
i83:SetAttribute("__mesh", true)
i83.Parent = i82
i82.Parent = i81
i81.Parent = i57
local i85 = Instance.new("Model")
i85.Name = "Candelabrum"
i85.WorldPivot = cf(-9.903427,1002.1929,8.592066,1,0,0,0,1,0,0,0,1)
-- ScaleFactor Candelabrum 1.000049
local i86 = Instance.new("Model")
i86.Name = "body"
i86.WorldPivot = cf(-9.903427,1002.1929,8.592066,1,0,0,0,1,0,0,0,1)
-- ScaleFactor body 1.000049
local i87 = Instance.new("Part")
i87.Name = "body_geom"
i87.Size = Vector3.new(1.6000785,3.774905,1.5775821)
i87.CFrame = cf(-9.9,1002.18744,8.6,1,0,0,0,1,0,0,0,1)
i87:SetAttribute("__mesh", true)
i87.Parent = i86
i86.Parent = i85
i85.Parent = i57
local i89 = Instance.new("Model")
i89.Name = "Candelabrum"
i89.WorldPivot = cf(9.896572,1002.1929,-8.407934,1,0,0,0,1,0,0,0,1)
-- ScaleFactor Candelabrum 1.000049
local i90 = Instance.new("Model")
i90.Name = "body"
i90.WorldPivot = cf(9.896572,1002.1929,-8.407934,1,0,0,0,1,0,0,0,1)
-- ScaleFactor body 1.000049
local i91 = Instance.new("Part")
i91.Name = "body_geom"
i91.Size = Vector3.new(1.6000785,3.774905,1.5775821)
i91.CFrame = cf(9.9,1002.18744,-8.4,1,0,0,0,1,0,0,0,1)
i91:SetAttribute("__mesh", true)
i91.Parent = i90
i90.Parent = i89
i89.Parent = i57
local i93 = Instance.new("Model")
i93.Name = "Candelabrum"
i93.WorldPivot = cf(9.896572,1002.1929,8.592066,1,0,0,0,1,0,0,0,1)
-- ScaleFactor Candelabrum 1.000049
local i94 = Instance.new("Model")
i94.Name = "body"
i94.WorldPivot = cf(9.896572,1002.1929,8.592066,1,0,0,0,1,0,0,0,1)
-- ScaleFactor body 1.000049
local i95 = Instance.new("Part")
i95.Name = "body_geom"
i95.Size = Vector3.new(1.6000785,3.774905,1.5775821)
i95.CFrame = cf(9.9,1002.18744,8.6,1,0,0,0,1,0,0,0,1)
i95:SetAttribute("__mesh", true)
i95.Parent = i94
i94.Parent = i93
i93.Parent = i57
local i97 = Instance.new("Model")
i97.Name = "MapTable"
i97.WorldPivot = cf(-8.90476,1001.3157,-0.998016,-0.00000004371139,0,1,0,1,0,-1,0,-0.00000004371139)
local i98 = Instance.new("Model")
i98.Name = "body"
i98.WorldPivot = cf(-8.90476,1001.3157,-0.998016,-0.00000004371139,0,1,0,1,0,-1,0,-0.00000004371139)
local i99 = Instance.new("Part")
i99.Name = "body_geom"
i99.Size = Vector3.new(3.610031,2.0390975,3.6)
i99.CFrame = cf(-8.9,1001.3196,-1,-0.00000004371139,0,1,0,1,0,-1,0,-0.00000004371139)
i99:SetAttribute("__mesh", true)
i99.Parent = i98
i98.Parent = i97
i97.Parent = i57
local i100 = Instance.new("Model")
i100.Name = "Chest"
i100.WorldPivot = cf(9.601465,1001.4042,-2.5990946,-0.00000004371139,0,-1,0,1,0,1,0,-0.00000004371139)
-- ScaleFactor Chest 1.0000489
local i101 = Instance.new("Model")
i101.Name = "body"
i101.WorldPivot = cf(9.601465,1001.4042,-2.5990946,-0.00000004371139,0,-1,0,1,0,1,0,-0.00000004371139)
-- ScaleFactor body 1.0000489
local i102 = Instance.new("Part")
i102.Name = "body_geom"
i102.Size = Vector3.new(2.1423638,2.2001076,1.6962584)
i102.CFrame = cf(9.6,1001.4,-2.5999734,-0.00000004371139,0,-1,0,1,0,1,0,-0.00000004371139)
i102:SetAttribute("__mesh", true)
i102.Parent = i101
i101.Parent = i100
i100.Parent = i57
local i103 = Instance.new("Model")
i103.Name = "Chest"
i103.WorldPivot = cf(9.601465,1001.4042,0.90090513,-0.00000004371139,0,-1,0,1,0,1,0,-0.00000004371139)
-- ScaleFactor Chest 1.0000489
local i104 = Instance.new("Model")
i104.Name = "body"
i104.WorldPivot = cf(9.601465,1001.4042,0.90090513,-0.00000004371139,0,-1,0,1,0,1,0,-0.00000004371139)
-- ScaleFactor body 1.0000489
local i105 = Instance.new("Part")
i105.Name = "body_geom"
i105.Size = Vector3.new(2.1423638,2.2001076,1.6962584)
i105.CFrame = cf(9.6,1001.4,0.9000262,-0.00000004371139,0,-1,0,1,0,1,0,-0.00000004371139)
i105:SetAttribute("__mesh", true)
i105.Parent = i104
i104.Parent = i103
i103.Parent = i57
local i106 = Instance.new("Part")
i106.Name = "Dais"
i106.Size = Vector3.new(10,1.2,3.9)
i106.CFrame = cf(0,1000.9,7.75,1,0,0,0,1,0,0,0,1)
i106:SetAttribute("__mesh", false)
i106.Parent = i57
local i107 = Instance.new("Part")
i107.Name = "DaisStep"
i107.Size = Vector3.new(7,0.6,1)
i107.CFrame = cf(0,1000.6,5.3,1,0,0,0,1,0,0,0,1)
i107:SetAttribute("__mesh", false)
i107.Parent = i57
local i108 = Instance.new("Part")
i108.Name = "Carpet"
i108.Size = Vector3.new(4,0.08,15.4)
i108.CFrame = cf(0,1000.34,-2.5,1,0,0,0,1,0,0,0,1)
i108:SetAttribute("__mesh", false)
i108.Parent = i57
local i109 = Instance.new("Part")
i109.Name = "CarpetDais"
i109.Size = Vector3.new(3,0.06,2.4)
i109.CFrame = cf(0,1001.53,6.6,1,0,0,0,1,0,0,0,1)
i109:SetAttribute("__mesh", false)
i109.Parent = i57
local i110 = Instance.new("Part")
i110.Name = "ColumnBase"
i110.Size = Vector3.new(2.2,0.6,2.2)
i110.CFrame = cf(-7.2,1000.6,-5.5,1,0,0,0,1,0,0,0,1)
i110:SetAttribute("__mesh", false)
i110.Parent = i57
local i111 = Instance.new("Part")
i111.Name = "Column"
i111.Size = Vector3.new(12.9,1.6,1.6)
i111.CFrame = cf(-7.2,1007.35,-5.5,-0.00000004371139,-1,0,1,-0.00000004371139,0,0,0,1)
i111:SetAttribute("__mesh", false)
i111.Parent = i57
local i112 = Instance.new("Part")
i112.Name = "ColumnCap"
i112.Size = Vector3.new(2.2,0.6,2.2)
i112.CFrame = cf(-7.2,1013.7,-5.5,1,0,0,0,1,0,0,0,1)
i112:SetAttribute("__mesh", false)
i112.Parent = i57
local i113 = Instance.new("Part")
i113.Name = "ColumnBase"
i113.Size = Vector3.new(2.2,0.6,2.2)
i113.CFrame = cf(-7.2,1000.6,3.5,1,0,0,0,1,0,0,0,1)
i113:SetAttribute("__mesh", false)
i113.Parent = i57
local i114 = Instance.new("Part")
i114.Name = "Column"
i114.Size = Vector3.new(12.9,1.6,1.6)
i114.CFrame = cf(-7.2,1007.35,3.5,-0.00000004371139,-1,0,1,-0.00000004371139,0,0,0,1)
i114:SetAttribute("__mesh", false)
i114.Parent = i57
local i115 = Instance.new("Part")
i115.Name = "ColumnCap"
i115.Size = Vector3.new(2.2,0.6,2.2)
i115.CFrame = cf(-7.2,1013.7,3.5,1,0,0,0,1,0,0,0,1)
i115:SetAttribute("__mesh", false)
i115.Parent = i57
local i116 = Instance.new("Part")
i116.Name = "ColumnBase"
i116.Size = Vector3.new(2.2,0.6,2.2)
i116.CFrame = cf(7.2,1000.6,-5.5,1,0,0,0,1,0,0,0,1)
i116:SetAttribute("__mesh", false)
i116.Parent = i57
local i117 = Instance.new("Part")
i117.Name = "Column"
i117.Size = Vector3.new(12.9,1.6,1.6)
i117.CFrame = cf(7.2,1007.35,-5.5,-0.00000004371139,-1,0,1,-0.00000004371139,0,0,0,1)
i117:SetAttribute("__mesh", false)
i117.Parent = i57
local i118 = Instance.new("Part")
i118.Name = "ColumnCap"
i118.Size = Vector3.new(2.2,0.6,2.2)
i118.CFrame = cf(7.2,1013.7,-5.5,1,0,0,0,1,0,0,0,1)
i118:SetAttribute("__mesh", false)
i118.Parent = i57
local i119 = Instance.new("Part")
i119.Name = "ColumnBase"
i119.Size = Vector3.new(2.2,0.6,2.2)
i119.CFrame = cf(7.2,1000.6,3.5,1,0,0,0,1,0,0,0,1)
i119:SetAttribute("__mesh", false)
i119.Parent = i57
local i120 = Instance.new("Part")
i120.Name = "Column"
i120.Size = Vector3.new(12.9,1.6,1.6)
i120.CFrame = cf(7.2,1007.35,3.5,-0.00000004371139,-1,0,1,-0.00000004371139,0,0,0,1)
i120:SetAttribute("__mesh", false)
i120.Parent = i57
local i121 = Instance.new("Part")
i121.Name = "ColumnCap"
i121.Size = Vector3.new(2.2,0.6,2.2)
i121.CFrame = cf(7.2,1013.7,3.5,1,0,0,0,1,0,0,0,1)
i121:SetAttribute("__mesh", false)
i121.Parent = i57
i57.Parent = store
local i122 = Instance.new("Model")
i122.Name = "Midnight_Barracks"
i122.WorldPivot = cf(-0.031988144,384.97623,-1190.5553,1,0,0,0,1,0,0,0,1)
i122:SetAttribute("DoorArch", "-7.6,7.6,12.5,0.5")
i122:SetAttribute("Fit", 1.25)
i122:SetAttribute("RoomRect", "0.0816,0.9217,0.2088,0.7407")
i122:SetAttribute("Yaw", 180.0)
local i123 = Instance.new("Model")
i123.Name = "walls"
i123.WorldPivot = cf(-0.031988144,384.97623,-1190.5553,1,0,0,0,1,0,0,0,1)
local i124 = Instance.new("Part")
i124.Name = "walls_geom"
i124.Size = Vector3.new(19.342161,13.624472,15.4151325)
i124.CFrame = cf(-0.00023646356,381.74173,-1190.6752,1,0,0,0,1,0,0,0,1)
i124:SetAttribute("__mesh", true)
i124.Parent = i123
i123.Parent = i122
local i125 = Instance.new("Model")
i125.Name = "roof"
i125.WorldPivot = cf(-0.031988144,384.97623,-1190.5553,1,0,0,0,1,0,0,0,1)
local i126 = Instance.new("Part")
i126.Name = "roof_geom"
i126.Size = Vector3.new(18.967028,6.87387,14.489669)
i126.CFrame = cf(-0.0071187974,391.49255,-1189.916,1,0,0,0,1,0,0,0,1)
i126:SetAttribute("__mesh", true)
i126.Parent = i125
i125.Parent = i122
local i127 = Instance.new("Model")
i127.Name = "door"
i127.WorldPivot = cf(-0.031988144,384.97623,-1190.5553,1,0,0,0,1,0,0,0,1)
local i128 = Instance.new("Part")
i128.Name = "door_geom"
i128.Size = Vector3.new(12.607156,9.564991,2.6044064)
i128.CFrame = cf(0.041276027,379.83902,-1195.6683,1,0,0,0,1,0,0,0,1)
i128:SetAttribute("__mesh", true)
i128.Parent = i127
i127.Parent = i122
i122.Parent = store
local i129 = Instance.new("Model")
i129.Name = "Midnight_Citadel"
i129.WorldPivot = cf(-0.08325386,390.6643,-1190.5344,1,0,0,0,1,0,0,0,1)
i129:SetAttribute("DoorArch", "-4.4,4.4,13.5,0.5")
i129:SetAttribute("RoofAt", 1.0)
i129:SetAttribute("RoomRect", "0.2104,0.7875,0.2380,0.7942")
i129:SetAttribute("Yaw", 0.0)
local i130 = Instance.new("Model")
i130.Name = "keep"
i130.WorldPivot = cf(-0.08325386,390.6643,-1190.5344,1,0,0,0,1,0,0,0,1)
local i131 = Instance.new("Part")
i131.Name = "keep_geom"
i131.Size = Vector3.new(28,32.76394,27.665611)
i131.CFrame = cf(0,390.64655,-1190.5262,1,0,0,0,1,0,0,0,1)
i131:SetAttribute("__mesh", true)
i131.Parent = i130
i130.Parent = i129
local i132 = Instance.new("Model")
i132.Name = "door"
i132.WorldPivot = cf(-0.08325386,390.6643,-1190.5344,1,0,0,0,1,0,0,0,1)
local i133 = Instance.new("Part")
i133.Name = "door_geom"
i133.Size = Vector3.new(11.877089,18.760777,4.449446)
i133.CFrame = cf(-0.01689601,383.60385,-1200.6693,1,0,0,0,1,0,0,0,1)
i133:SetAttribute("__mesh", true)
i133.Parent = i132
i132.Parent = i129
i129.Parent = store
local i134 = Instance.new("Model")
i134.Name = "Midnight_Barracks_Interior"
i134.WorldPivot = cf(0,1000,0,1,0,0,0,1,0,0,0,1)
local i135 = Instance.new("Model")
i135.Name = "Cot"
i135.WorldPivot = cf(-10.404516,1001.35974,-2.6944075,-0.00000004371139,0,1,0,1,0,-1,0,-0.00000004371139)
-- ScaleFactor Cot 0.88335496
local i136 = Instance.new("Model")
i136.Name = "body"
i136.WorldPivot = cf(-10.404516,1001.35974,-2.6944075,-0.00000004371139,0,1,0,1,0,-1,0,-0.00000004371139)
-- ScaleFactor body 0.88335496
local i137 = Instance.new("Part")
i137.Name = "body_geom"
i137.Size = Vector3.new(5.30013,2.107565,2.4506707)
i137.CFrame = cf(-10.399987,1001.35376,-2.7,-0.00000004371139,0,1,0,1,0,-1,0,-0.00000004371139)
i137:SetAttribute("__mesh", true)
i137.Parent = i136
i136.Parent = i135
i135.Parent = i134
local i138 = Instance.new("Model")
i138.Name = "Cot"
i138.WorldPivot = cf(-10.404516,1001.35974,2.7055926,-0.00000004371139,0,1,0,1,0,-1,0,-0.00000004371139)
-- ScaleFactor Cot 0.88335496
local i139 = Instance.new("Model")
i139.Name = "body"
i139.WorldPivot = cf(-10.404516,1001.35974,2.7055926,-0.00000004371139,0,1,0,1,0,-1,0,-0.00000004371139)
-- ScaleFactor body 0.88335496
local i140 = Instance.new("Part")
i140.Name = "body_geom"
i140.Size = Vector3.new(5.30013,2.107565,2.4506707)
i140.CFrame = cf(-10.399987,1001.35376,2.7,-0.00000004371139,0,1,0,1,0,-1,0,-0.00000004371139)
i140:SetAttribute("__mesh", true)
i140.Parent = i139
i139.Parent = i138
i138.Parent = i134
local i141 = Instance.new("Model")
i141.Name = "Cot"
i141.WorldPivot = cf(10.395483,1001.35974,-2.6944075,-0.00000004371139,0,1,0,1,0,-1,0,-0.00000004371139)
-- ScaleFactor Cot 0.88335496
local i142 = Instance.new("Model")
i142.Name = "body"
i142.WorldPivot = cf(10.395483,1001.35974,-2.6944075,-0.00000004371139,0,1,0,1,0,-1,0,-0.00000004371139)
-- ScaleFactor body 0.88335496
local i143 = Instance.new("Part")
i143.Name = "body_geom"
i143.Size = Vector3.new(5.30013,2.107565,2.4506707)
i143.CFrame = cf(10.400012,1001.35376,-2.7,-0.00000004371139,0,1,0,1,0,-1,0,-0.00000004371139)
i143:SetAttribute("__mesh", true)
i143.Parent = i142
i142.Parent = i141
i141.Parent = i134
local i144 = Instance.new("Model")
i144.Name = "Cot"
i144.WorldPivot = cf(10.395483,1001.35974,2.7055926,-0.00000004371139,0,1,0,1,0,-1,0,-0.00000004371139)
-- ScaleFactor Cot 0.88335496
local i145 = Instance.new("Model")
i145.Name = "body"
i145.WorldPivot = cf(10.395483,1001.35974,2.7055926,-0.00000004371139,0,1,0,1,0,-1,0,-0.00000004371139)
-- ScaleFactor body 0.88335496
local i146 = Instance.new("Part")
i146.Name = "body_geom"
i146.Size = Vector3.new(5.30013,2.107565,2.4506707)
i146.CFrame = cf(10.400012,1001.35376,2.7,-0.00000004371139,0,1,0,1,0,-1,0,-0.00000004371139)
i146:SetAttribute("__mesh", true)
i146.Parent = i145
i145.Parent = i144
i144.Parent = i134
local i147 = Instance.new("Model")
i147.Name = "Alchemy"
i147.WorldPivot = cf(-5.204075,1002.1052,4.3954835,1,0,0,0,1,0,0,0,1)
-- ScaleFactor Alchemy 1.0000246
local i148 = Instance.new("Model")
i148.Name = "body"
i148.WorldPivot = cf(-5.204075,1002.1052,4.3954835,1,0,0,0,1,0,0,0,1)
-- ScaleFactor body 1.0000246
local i149 = Instance.new("Part")
i149.Name = "body_geom"
i149.Size = Vector3.new(3.1451802,3.6000884,2.233854)
i149.CFrame = cf(-5.2,1002.0999,4.4,1,0,0,0,1,0,0,0,1)
i149:SetAttribute("__mesh", true)
i149.Parent = i148
i148.Parent = i147
i147.Parent = i134
local i151 = Instance.new("Model")
i151.Name = "Coil"
i151.WorldPivot = cf(-0.0027463436,1003.19824,4.2902346,1,0,0,0,1,0,0,0,1)
-- ScaleFactor Coil 0.96044856
local i152 = Instance.new("Model")
i152.Name = "body"
i152.WorldPivot = cf(-0.0027463436,1003.19824,4.2902346,1,0,0,0,1,0,0,0,1)
-- ScaleFactor body 0.96044856
local i153 = Instance.new("Part")
i153.Name = "body_geom"
i153.Size = Vector3.new(2.324724,5.7626915,2.4001176)
i153.CFrame = cf(0.000000033294782,1003.1813,4.299966,1,0,0,0,1,0,0,0,1)
i153:SetAttribute("__mesh", true)
i153.Parent = i152
i152.Parent = i151
i151.Parent = i134
local i155 = Instance.new("Model")
i155.Name = "Shelf"
i155.WorldPivot = cf(5.1937814,1002.8778,5.193042,1,0,0,0,1,0,0,0,1)
-- ScaleFactor Shelf 0.92857146
local i156 = Instance.new("Model")
i156.Name = "body"
i156.WorldPivot = cf(5.1937814,1002.8778,5.193042,1,0,0,0,1,0,0,0,1)
-- ScaleFactor body 0.92857146
local i157 = Instance.new("Part")
i157.Name = "body_geom"
i157.Size = Vector3.new(1.9681162,5.1417265,1.3000001)
i157.CFrame = cf(5.2,1002.8708,5.1999564,1,0,0,0,1,0,0,0,1)
i157:SetAttribute("__mesh", true)
i157.Parent = i156
i156.Parent = i155
i155.Parent = i134
local i158 = Instance.new("Model")
i158.Name = "Cauldron"
i158.WorldPivot = cf(-6.8022404,1001.59,0.5976807,1,0,0,0,1,0,0,0,1)
-- ScaleFactor Cauldron 0.9285714
local i159 = Instance.new("Model")
i159.Name = "body"
i159.WorldPivot = cf(-6.8022404,1001.59,0.5976807,1,0,0,0,1,0,0,0,1)
-- ScaleFactor body 0.9285714
local i160 = Instance.new("Part")
i160.Name = "body_geom"
i160.Size = Vector3.new(2.0383463,2.6,2.0688803)
i160.CFrame = cf(-6.7999997,1001.6,0.5999477,1,0,0,0,1,0,0,0,1)
i160:SetAttribute("__mesh", true)
i160.Parent = i159
i159.Parent = i158
i158.Parent = i134
local i162 = Instance.new("Model")
i162.Name = "Candelabrum"
i162.WorldPivot = cf(7.995685,1001.9342,4.5956054,1,0,0,0,1,0,0,0,1)
-- ScaleFactor Candelabrum 0.9375459
local i163 = Instance.new("Model")
i163.Name = "body"
i163.WorldPivot = cf(7.995685,1001.9342,4.5956054,1,0,0,0,1,0,0,0,1)
-- ScaleFactor body 0.9375459
local i164 = Instance.new("Part")
i164.Name = "body_geom"
i164.Size = Vector3.new(1.4938203,3.2628074,1.5000734)
i164.CFrame = cf(8,1001.9314,4.599954,1,0,0,0,1,0,0,0,1)
i164:SetAttribute("__mesh", true)
i164.Parent = i163
i163.Parent = i162
i162.Parent = i134
local i166 = Instance.new("Model")
i166.Name = "Web_L"
i166.WorldPivot = cf(-11.40074,1008.709,5.3963256,0.70710677,0,-0.70710677,0,1,0,0.70710677,0,0.70710677)
local i167 = Instance.new("Model")
i167.Name = "body"
i167.WorldPivot = cf(-11.40074,1008.709,5.3963256,0.70710677,0,-0.70710677,0,1,0,0.70710677,0,0.70710677)
local i168 = Instance.new("Part")
i168.Name = "body_geom"
i168.Size = Vector3.new(1.7521302,2.4152977,0.4)
i168.CFrame = cf(-11.399992,1008.7076,5.4000077,0.70710677,0,-0.70710677,0,1,0,0.70710677,0,0.70710677)
i168:SetAttribute("__mesh", true)
i168.Parent = i167
i167.Parent = i166
i166.Parent = i134
local i169 = Instance.new("Model")
i169.Name = "Web_R"
i169.WorldPivot = cf(11.396325,1008.709,5.40074,0.70710677,0,0.70710677,0,1,0,-0.70710677,0,0.70710677)
local i170 = Instance.new("Model")
i170.Name = "body"
i170.WorldPivot = cf(11.396325,1008.709,5.40074,0.70710677,0,0.70710677,0,1,0,-0.70710677,0,0.70710677)
local i171 = Instance.new("Part")
i171.Name = "body_geom"
i171.Size = Vector3.new(1.7521302,2.4152977,0.4)
i171.CFrame = cf(11.400007,1008.7076,5.3999925,0.70710677,0,0.70710677,0,1,0,-0.70710677,0,0.70710677)
i171:SetAttribute("__mesh", true)
i171.Parent = i170
i170.Parent = i169
i169.Parent = i134
i134.Parent = store
local i172 = Instance.new("Model")
i172.Name = "Midnight_Citadel_Interior"
i172.WorldPivot = cf(0,1000,0,1,0,0,0,1,0,0,0,1)
local i173 = Instance.new("Model")
i173.Name = "Throne"
i173.WorldPivot = cf(-0.003816247,1004.2366,5.894629,1,0,0,0,1,0,0,0,1)
-- ScaleFactor Throne 0.9500116
local i174 = Instance.new("Model")
i174.Name = "body"
i174.WorldPivot = cf(-0.003816247,1004.2366,5.894629,1,0,0,0,1,0,0,0,1)
-- ScaleFactor body 0.9500116
local i175 = Instance.new("Part")
i175.Name = "body_geom"
i175.Size = Vector3.new(3.8000464,5.8591375,2.9736004)
i175.CFrame = cf(0.000023161527,1004.22925,5.8999634,1,0,0,0,1,0,0,0,1)
i175:SetAttribute("__mesh", true)
i175.Parent = i174
i174.Parent = i173
i173.Parent = i172
local i176 = Instance.new("Model")
i176.Name = "Alchemy"
i176.WorldPivot = cf(-6.6045165,1002.1052,-0.49592507,-0.00000004371139,0,1,0,1,0,-1,0,-0.00000004371139)
-- ScaleFactor Alchemy 1.0000246
local i177 = Instance.new("Model")
i177.Name = "body"
i177.WorldPivot = cf(-6.6045165,1002.1052,-0.49592507,-0.00000004371139,0,1,0,1,0,-1,0,-0.00000004371139)
-- ScaleFactor body 1.0000246
local i178 = Instance.new("Part")
i178.Name = "body_geom"
i178.Size = Vector3.new(3.1451802,3.6000884,2.233854)
i178.CFrame = cf(-6.6,1002.0999,-0.50000006,-0.00000004371139,0,1,0,1,0,-1,0,-0.00000004371139)
i178:SetAttribute("__mesh", true)
i178.Parent = i177
i177.Parent = i176
i176.Parent = i172
local i180 = Instance.new("Model")
i180.Name = "Shelf"
i180.WorldPivot = cf(7.406958,1002.8778,-0.50621843,-0.00000004371139,0,-1,0,1,0,1,0,-0.00000004371139)
-- ScaleFactor Shelf 0.92857146
local i181 = Instance.new("Model")
i181.Name = "body"
i181.WorldPivot = cf(7.406958,1002.8778,-0.50621843,-0.00000004371139,0,-1,0,1,0,1,0,-0.00000004371139)
-- ScaleFactor body 0.92857146
local i182 = Instance.new("Part")
i182.Name = "body_geom"
i182.Size = Vector3.new(1.9681162,5.1417265,1.3000001)
i182.CFrame = cf(7.4000435,1002.8708,-0.5,-0.00000004371139,0,-1,0,1,0,1,0,-0.00000004371139)
i182:SetAttribute("__mesh", true)
i182.Parent = i181
i181.Parent = i180
i180.Parent = i172
local i183 = Instance.new("Model")
i183.Name = "Coil"
i183.WorldPivot = cf(6.197253,1003.19824,5.5902343,1,0,0,0,1,0,0,0,1)
-- ScaleFactor Coil 0.96044856
local i184 = Instance.new("Model")
i184.Name = "body"
i184.WorldPivot = cf(6.197253,1003.19824,5.5902343,1,0,0,0,1,0,0,0,1)
-- ScaleFactor body 0.96044856
local i185 = Instance.new("Part")
i185.Name = "body_geom"
i185.Size = Vector3.new(2.324724,5.7626915,2.4001176)
i185.CFrame = cf(6.2,1003.1813,5.5999656,1,0,0,0,1,0,0,0,1)
i185:SetAttribute("__mesh", true)
i185.Parent = i184
i184.Parent = i183
i183.Parent = i172
local i187 = Instance.new("Model")
i187.Name = "Cauldron"
i187.WorldPivot = cf(-6.202068,1001.49084,5.397925,1,0,0,0,1,0,0,0,1)
-- ScaleFactor Cauldron 0.8571429
local i188 = Instance.new("Model")
i188.Name = "body"
i188.WorldPivot = cf(-6.202068,1001.49084,5.397925,1,0,0,0,1,0,0,0,1)
-- ScaleFactor body 0.8571429
local i189 = Instance.new("Part")
i189.Name = "body_geom"
i189.Size = Vector3.new(1.8815507,2.4,1.9097358)
i189.CFrame = cf(-6.2,1001.5,5.4000177,1,0,0,0,1,0,0,0,1)
i189:SetAttribute("__mesh", true)
i189.Parent = i188
i188.Parent = i187
i187.Parent = i172
local i191 = Instance.new("Model")
i191.Name = "Candelabrum"
i191.WorldPivot = cf(-3.2043152,1001.9342,3.5956054,1,0,0,0,1,0,0,0,1)
-- ScaleFactor Candelabrum 0.9375459
local i192 = Instance.new("Model")
i192.Name = "body"
i192.WorldPivot = cf(-3.2043152,1001.9342,3.5956054,1,0,0,0,1,0,0,0,1)
-- ScaleFactor body 0.9375459
local i193 = Instance.new("Part")
i193.Name = "body_geom"
i193.Size = Vector3.new(1.4938203,3.2628074,1.5000734)
i193.CFrame = cf(-3.2,1001.9314,3.5999544,1,0,0,0,1,0,0,0,1)
i193:SetAttribute("__mesh", true)
i193.Parent = i192
i192.Parent = i191
i191.Parent = i172
local i195 = Instance.new("Model")
i195.Name = "Candelabrum"
i195.WorldPivot = cf(3.195685,1001.9342,3.5956054,1,0,0,0,1,0,0,0,1)
-- ScaleFactor Candelabrum 0.9375459
local i196 = Instance.new("Model")
i196.Name = "body"
i196.WorldPivot = cf(3.195685,1001.9342,3.5956054,1,0,0,0,1,0,0,0,1)
-- ScaleFactor body 0.9375459
local i197 = Instance.new("Part")
i197.Name = "body_geom"
i197.Size = Vector3.new(1.4938203,3.2628074,1.5000734)
i197.CFrame = cf(3.2,1001.9314,3.5999544,1,0,0,0,1,0,0,0,1)
i197:SetAttribute("__mesh", true)
i197.Parent = i196
i196.Parent = i195
i195.Parent = i172
local i199 = Instance.new("Model")
i199.Name = "Candelabrum"
i199.WorldPivot = cf(-6.804315,1001.9342,-6.4043946,1,0,0,0,1,0,0,0,1)
-- ScaleFactor Candelabrum 0.9375459
local i200 = Instance.new("Model")
i200.Name = "body"
i200.WorldPivot = cf(-6.804315,1001.9342,-6.4043946,1,0,0,0,1,0,0,0,1)
-- ScaleFactor body 0.9375459
local i201 = Instance.new("Part")
i201.Name = "body_geom"
i201.Size = Vector3.new(1.4938203,3.2628074,1.5000734)
i201.CFrame = cf(-6.8,1001.9314,-6.400046,1,0,0,0,1,0,0,0,1)
i201:SetAttribute("__mesh", true)
i201.Parent = i200
i200.Parent = i199
i199.Parent = i172
local i203 = Instance.new("Model")
i203.Name = "Candelabrum"
i203.WorldPivot = cf(6.7956853,1001.9342,-6.4043946,1,0,0,0,1,0,0,0,1)
-- ScaleFactor Candelabrum 0.9375459
local i204 = Instance.new("Model")
i204.Name = "body"
i204.WorldPivot = cf(6.7956853,1001.9342,-6.4043946,1,0,0,0,1,0,0,0,1)
-- ScaleFactor body 0.9375459
local i205 = Instance.new("Part")
i205.Name = "body_geom"
i205.Size = Vector3.new(1.4938203,3.2628074,1.5000734)
i205.CFrame = cf(6.8,1001.9314,-6.400046,1,0,0,0,1,0,0,0,1)
i205:SetAttribute("__mesh", true)
i205.Parent = i204
i204.Parent = i203
i203.Parent = i172
local i207 = Instance.new("Model")
i207.Name = "Web_L"
i207.WorldPivot = cf(-7.60074,1010.209,7.1963253,0.70710677,0,-0.70710677,0,1,0,0.70710677,0,0.70710677)
local i208 = Instance.new("Model")
i208.Name = "body"
i208.WorldPivot = cf(-7.60074,1010.209,7.1963253,0.70710677,0,-0.70710677,0,1,0,0.70710677,0,0.70710677)
local i209 = Instance.new("Part")
i209.Name = "body_geom"
i209.Size = Vector3.new(1.7521302,2.4152977,0.4)
i209.CFrame = cf(-7.5999923,1010.2076,7.2000074,0.70710677,0,-0.70710677,0,1,0,0.70710677,0,0.70710677)
i209:SetAttribute("__mesh", true)
i209.Parent = i208
i208.Parent = i207
i207.Parent = i172
local i210 = Instance.new("Model")
i210.Name = "Web_R"
i210.WorldPivot = cf(7.5963254,1010.209,7.20074,0.70710677,0,0.70710677,0,1,0,-0.70710677,0,0.70710677)
local i211 = Instance.new("Model")
i211.Name = "body"
i211.WorldPivot = cf(7.5963254,1010.209,7.20074,0.70710677,0,0.70710677,0,1,0,-0.70710677,0,0.70710677)
local i212 = Instance.new("Part")
i212.Name = "body_geom"
i212.Size = Vector3.new(1.7521302,2.4152977,0.4)
i212.CFrame = cf(7.6000075,1010.2076,7.199992,0.70710677,0,0.70710677,0,1,0,-0.70710677,0,0.70710677)
i212:SetAttribute("__mesh", true)
i212.Parent = i211
i211.Parent = i210
i210.Parent = i172
local i213 = Instance.new("Part")
i213.Name = "Dais"
i213.Size = Vector3.new(8,1,3)
i213.CFrame = cf(0,1000.8,5.6,1,0,0,0,1,0,0,0,1)
i213:SetAttribute("__mesh", false)
i213.Parent = i172
local i214 = Instance.new("Part")
i214.Name = "DaisStep"
i214.Size = Vector3.new(6,0.5,0.9)
i214.CFrame = cf(0,1000.55,3.65,1,0,0,0,1,0,0,0,1)
i214:SetAttribute("__mesh", false)
i214.Parent = i172
local i215 = Instance.new("Part")
i215.Name = "Carpet"
i215.Size = Vector3.new(3,0.08,11.2)
i215.CFrame = cf(0,1000.34,-2.4,1,0,0,0,1,0,0,0,1)
i215:SetAttribute("__mesh", false)
i215.Parent = i172
i172.Parent = store
local i216 = Instance.new("Model")
i216.Name = "Temple_Barracks"
i216.WorldPivot = cf(-0.054555416,384.97543,-1190.5771,1,0,0,0,1,0,0,0,1)
i216:SetAttribute("DoorArch", "-3.6,3.6,8.6,0.5")
i216:SetAttribute("Fit", 1.25)
i216:SetAttribute("RoomRect", "0.1684,0.8346,0.2351,0.7384")
i216:SetAttribute("Yaw", 180.0)
local i217 = Instance.new("Model")
i217.Name = "walls"
i217.WorldPivot = cf(-0.054555416,384.97543,-1190.5771,1,0,0,0,1,0,0,0,1)
local i218 = Instance.new("Part")
i218.Name = "walls_geom"
i218.Size = Vector3.new(25.653057,11.845237,18.881601)
i218.CFrame = cf(-0.027391171,380.86185,-1190.276,1,0,0,0,1,0,0,0,1)
i218:SetAttribute("__mesh", true)
i218.Parent = i217
i217.Parent = i216
local i219 = Instance.new("Model")
i219.Name = "roof"
i219.WorldPivot = cf(-0.054555416,384.97543,-1190.5771,1,0,0,0,1,0,0,0,1)
local i220 = Instance.new("Part")
i220.Name = "roof_geom"
i220.Size = Vector3.new(29.310057,20,24.182278)
i220.CFrame = cf(-0.000000023841835,384.92966,-1190.5245,1,0,0,0,1,0,0,0,1)
i220:SetAttribute("__mesh", true)
i220.Parent = i219
i219.Parent = i216
local i221 = Instance.new("Model")
i221.Name = "door"
i221.WorldPivot = cf(-0.054555416,384.97543,-1190.5771,1,0,0,0,1,0,0,0,1)
local i222 = Instance.new("Part")
i222.Name = "door_geom"
i222.Size = Vector3.new(8.714521,8.767237,7.4086595)
i222.CFrame = cf(-0.038771104,379.31763,-1198.9163,1,0,0,0,1,0,0,0,1)
i222:SetAttribute("__mesh", true)
i222.Parent = i221
i221.Parent = i216
i216.Parent = store
local i223 = Instance.new("Model")
i223.Name = "Temple_Citadel"
i223.WorldPivot = cf(-0.07482386,390.6984,-1190.5475,1,0,0,0,1,0,0,0,1)
i223:SetAttribute("DoorArch", "-5.3,5.3,15,0.5")
i223:SetAttribute("RoofAt", 0.9227819420986187)
i223:SetAttribute("RoomRect", "0.1671,0.8304,0.1803,0.8325")
i223:SetAttribute("Yaw", 0.0)
local i224 = Instance.new("Model")
i224.Name = "keep"
i224.WorldPivot = cf(-0.07482386,390.6984,-1190.5475,1,0,0,0,1,0,0,0,1)
local i225 = Instance.new("Part")
i225.Name = "keep_geom"
i225.Size = Vector3.new(27.958748,35.574585,28)
i225.CFrame = cf(-0.00020885468,390.65012,-1190.527,1,0,0,0,1,0,0,0,1)
i225:SetAttribute("__mesh", true)
i225.Parent = i224
i224.Parent = i223
local i226 = Instance.new("Model")
i226.Name = "door"
i226.WorldPivot = cf(-0.07482386,390.6984,-1190.5475,1,0,0,0,1,0,0,0,1)
local i227 = Instance.new("Part")
i227.Name = "door_geom"
i227.Size = Vector3.new(16.238594,20.714985,5.2086873)
i227.CFrame = cf(0.014765263,385.35794,-1201.042,1,0,0,0,1,0,0,0,1)
i227:SetAttribute("__mesh", true)
i227.Parent = i226
i226.Parent = i223
i223.Parent = store
local i228 = Instance.new("Model")
i228.Name = "Temple_Barracks_Interior"
i228.WorldPivot = cf(0,1000,0,1,0,0,0,1,0,0,0,1)
local i229 = Instance.new("Model")
i229.Name = "Rack_L"
i229.WorldPivot = cf(-4.205073,1002.2339,4.9956055,1,0,0,0,1,0,0,0,1)
-- ScaleFactor Rack_L 0.9286169
local i230 = Instance.new("Model")
i230.Name = "body"
i230.WorldPivot = cf(-4.205073,1002.2339,4.9956055,1,0,0,0,1,0,0,0,1)
-- ScaleFactor body 0.9286169
local i231 = Instance.new("Part")
i231.Name = "body_geom"
i231.Size = Vector3.new(2.1007085,3.8585312,1.3000636)
i231.CFrame = cf(-4.199987,1002.2292,5.000026,1,0,0,0,1,0,0,0,1)
i231:SetAttribute("__mesh", true)
i231.Parent = i230
i230.Parent = i229
i229.Parent = i228
local i232 = Instance.new("Model")
i232.Name = "Rack_R"
i232.WorldPivot = cf(4.1949267,1002.2339,4.9956055,1,0,0,0,1,0,0,0,1)
-- ScaleFactor Rack_R 0.9286169
local i233 = Instance.new("Model")
i233.Name = "body"
i233.WorldPivot = cf(4.1949267,1002.2339,4.9956055,1,0,0,0,1,0,0,0,1)
-- ScaleFactor body 0.9286169
local i234 = Instance.new("Part")
i234.Name = "body_geom"
i234.Size = Vector3.new(2.1007085,3.8585312,1.3000636)
i234.CFrame = cf(4.2000127,1002.2292,5.000026,1,0,0,0,1,0,0,0,1)
i234:SetAttribute("__mesh", true)
i234.Parent = i233
i233.Parent = i232
i232.Parent = i228
local i235 = Instance.new("Model")
i235.Name = "Gong"
i235.WorldPivot = cf(-0.00361228,1002.06635,4.796094,1,0,0,0,1,0,0,0,1)
-- ScaleFactor Gong 0.900022
local i236 = Instance.new("Model")
i236.Name = "body"
i236.WorldPivot = cf(-0.00361228,1002.06635,4.796094,1,0,0,0,1,0,0,0,1)
-- ScaleFactor body 0.900022
local i237 = Instance.new("Part")
i237.Name = "body_geom"
i237.Size = Vector3.new(3.600088,3.5290377,1.4345733)
i237.CFrame = cf(-0.00000000721775,1002.06445,4.8000493,1,0,0,0,1,0,0,0,1)
i237:SetAttribute("__mesh", true)
i237.Parent = i236
i236.Parent = i235
i235.Parent = i228
local i238 = Instance.new("Model")
i238.Name = "Lantern_L"
i238.WorldPivot = cf(-8.60127,1002.2768,4.896094,1,0,0,0,1,0,0,0,1)
-- ScaleFactor Lantern_L 0.937546
local i239 = Instance.new("Model")
i239.Name = "body"
i239.WorldPivot = cf(-8.60127,1002.2768,4.896094,1,0,0,0,1,0,0,0,1)
-- ScaleFactor body 0.937546
local i240 = Instance.new("Part")
i240.Name = "body_geom"
i240.Size = Vector3.new(1.4968369,3.9460504,1.5000736)
i240.CFrame = cf(-8.6,1002.273,4.899985,1,0,0,0,1,0,0,0,1)
i240:SetAttribute("__mesh", true)
i240.Parent = i239
i239.Parent = i238
i238.Parent = i228
local i242 = Instance.new("Model")
i242.Name = "Lantern_R"
i242.WorldPivot = cf(8.598731,1002.2768,4.896094,1,0,0,0,1,0,0,0,1)
-- ScaleFactor Lantern_R 0.937546
local i243 = Instance.new("Model")
i243.Name = "body"
i243.WorldPivot = cf(8.598731,1002.2768,4.896094,1,0,0,0,1,0,0,0,1)
-- ScaleFactor body 0.937546
local i244 = Instance.new("Part")
i244.Name = "body_geom"
i244.Size = Vector3.new(1.4968369,3.9460504,1.5000736)
i244.CFrame = cf(8.6,1002.273,4.899985,1,0,0,0,1,0,0,0,1)
i244:SetAttribute("__mesh", true)
i244.Parent = i243
i243.Parent = i242
i242.Parent = i228
local i246 = Instance.new("Part")
i246.Name = "Mat"
i246.Size = Vector3.new(3.6,0.12,5.4)
i246.CFrame = cf(-6.4,1000.36,0.2,1,0,0,0,1,0,0,0,1)
i246:SetAttribute("__mesh", false)
i246.Parent = i228
local i247 = Instance.new("Part")
i247.Name = "MatBorder"
i247.Size = Vector3.new(3.9,0.1,5.7)
i247.CFrame = cf(-6.4,1000.33,0.2,1,0,0,0,1,0,0,0,1)
i247:SetAttribute("__mesh", false)
i247.Parent = i228
local i248 = Instance.new("Part")
i248.Name = "Mat"
i248.Size = Vector3.new(3.6,0.12,5.4)
i248.CFrame = cf(6.4,1000.36,0.2,1,0,0,0,1,0,0,0,1)
i248:SetAttribute("__mesh", false)
i248.Parent = i228
local i249 = Instance.new("Part")
i249.Name = "MatBorder"
i249.Size = Vector3.new(3.9,0.1,5.7)
i249.CFrame = cf(6.4,1000.33,0.2,1,0,0,0,1,0,0,0,1)
i249:SetAttribute("__mesh", false)
i249.Parent = i228
local i250 = Instance.new("Part")
i250.Name = "ScreenPanel"
i250.Size = Vector3.new(1.4,4.6,0.12)
i250.CFrame = cf(8.8,1002.6,-5,0.20791166,0,-0.9781476,0,1,0,0.9781476,0,0.20791166)
i250:SetAttribute("__mesh", false)
i250.Parent = i228
local i251 = Instance.new("Part")
i251.Name = "ScreenFrame"
i251.Size = Vector3.new(0.14,4.7,0.18)
i251.CFrame = cf(8.654462,1002.6,-5.6847034,0.20791166,0,-0.9781476,0,1,0,0.9781476,0,0.20791166)
i251:SetAttribute("__mesh", false)
i251.Parent = i228
local i252 = Instance.new("Part")
i252.Name = "ScreenFrame"
i252.Size = Vector3.new(0.14,4.7,0.18)
i252.CFrame = cf(8.9455385,1002.6,-4.3152966,0.20791166,0,-0.9781476,0,1,0,0.9781476,0,0.20791166)
i252:SetAttribute("__mesh", false)
i252.Parent = i228
local i253 = Instance.new("Part")
i253.Name = "ScreenFrame"
i253.Size = Vector3.new(1.5,0.14,0.18)
i253.CFrame = cf(8.8,1004.89996,-5,0.20791166,0,-0.9781476,0,1,0,0.9781476,0,0.20791166)
i253:SetAttribute("__mesh", false)
i253.Parent = i228
local i254 = Instance.new("Part")
i254.Name = "ScreenPanel"
i254.Size = Vector3.new(1.4,4.6,0.12)
i254.CFrame = cf(8.8,1002.6,-3.6000001,-0.20791174,0,-0.9781476,0,1,0,0.9781476,0,-0.20791174)
i254:SetAttribute("__mesh", false)
i254.Parent = i228
local i255 = Instance.new("Part")
i255.Name = "ScreenFrame"
i255.Size = Vector3.new(0.14,4.7,0.18)
i255.CFrame = cf(8.9455385,1002.6,-4.2847033,-0.20791174,0,-0.9781476,0,1,0,0.9781476,0,-0.20791174)
i255:SetAttribute("__mesh", false)
i255.Parent = i228
local i256 = Instance.new("Part")
i256.Name = "ScreenFrame"
i256.Size = Vector3.new(0.14,4.7,0.18)
i256.CFrame = cf(8.654462,1002.6,-2.9152968,-0.20791174,0,-0.9781476,0,1,0,0.9781476,0,-0.20791174)
i256:SetAttribute("__mesh", false)
i256.Parent = i228
local i257 = Instance.new("Part")
i257.Name = "ScreenFrame"
i257.Size = Vector3.new(1.5,0.14,0.18)
i257.CFrame = cf(8.8,1004.89996,-3.6000001,-0.20791174,0,-0.9781476,0,1,0,0.9781476,0,-0.20791174)
i257:SetAttribute("__mesh", false)
i257.Parent = i228
local i258 = Instance.new("Part")
i258.Name = "ScreenPanel"
i258.Size = Vector3.new(1.4,4.6,0.12)
i258.CFrame = cf(8.8,1002.6,-2.2,0.20791166,0,-0.9781476,0,1,0,0.9781476,0,0.20791166)
i258:SetAttribute("__mesh", false)
i258.Parent = i228
local i259 = Instance.new("Part")
i259.Name = "ScreenFrame"
i259.Size = Vector3.new(0.14,4.7,0.18)
i259.CFrame = cf(8.654462,1002.6,-2.8847034,0.20791166,0,-0.9781476,0,1,0,0.9781476,0,0.20791166)
i259:SetAttribute("__mesh", false)
i259.Parent = i228
local i260 = Instance.new("Part")
i260.Name = "ScreenFrame"
i260.Size = Vector3.new(0.14,4.7,0.18)
i260.CFrame = cf(8.9455385,1002.6,-1.5152967,0.20791166,0,-0.9781476,0,1,0,0.9781476,0,0.20791166)
i260:SetAttribute("__mesh", false)
i260.Parent = i228
local i261 = Instance.new("Part")
i261.Name = "ScreenFrame"
i261.Size = Vector3.new(1.5,0.14,0.18)
i261.CFrame = cf(8.8,1004.89996,-2.2,0.20791166,0,-0.9781476,0,1,0,0.9781476,0,0.20791166)
i261:SetAttribute("__mesh", false)
i261.Parent = i228
local i262 = Instance.new("Part")
i262.Name = "ScreenPanel"
i262.Size = Vector3.new(1.4,4.6,0.12)
i262.CFrame = cf(8.8,1002.6,-0.8000002,-0.20791174,0,-0.9781476,0,1,0,0.9781476,0,-0.20791174)
i262:SetAttribute("__mesh", false)
i262.Parent = i228
local i263 = Instance.new("Part")
i263.Name = "ScreenFrame"
i263.Size = Vector3.new(0.14,4.7,0.18)
i263.CFrame = cf(8.9455385,1002.6,-1.4847035,-0.20791174,0,-0.9781476,0,1,0,0.9781476,0,-0.20791174)
i263:SetAttribute("__mesh", false)
i263.Parent = i228
local i264 = Instance.new("Part")
i264.Name = "ScreenFrame"
i264.Size = Vector3.new(0.14,4.7,0.18)
i264.CFrame = cf(8.654462,1002.6,-0.11529684,-0.20791174,0,-0.9781476,0,1,0,0.9781476,0,-0.20791174)
i264:SetAttribute("__mesh", false)
i264.Parent = i228
local i265 = Instance.new("Part")
i265.Name = "ScreenFrame"
i265.Size = Vector3.new(1.5,0.14,0.18)
i265.CFrame = cf(8.8,1004.89996,-0.8000002,-0.20791174,0,-0.9781476,0,1,0,0.9781476,0,-0.20791174)
i265:SetAttribute("__mesh", false)
i265.Parent = i228
i228.Parent = store
local i266 = Instance.new("Model")
i266.Name = "Temple_Citadel_Interior"
i266.WorldPivot = cf(0,1000,0,1,0,0,0,1,0,0,0,1)
local i267 = Instance.new("Model")
i267.Name = "Throne"
i267.WorldPivot = cf(-0.0030975342,1003.25415,7.7938967,1,0,0,0,1,0,0,0,1)
-- ScaleFactor Throne 0.8823653
local i268 = Instance.new("Model")
i268.Name = "body"
i268.WorldPivot = cf(-0.0030975342,1003.25415,7.7938967,1,0,0,0,1,0,0,0,1)
-- ScaleFactor body 0.8823653
local i269 = Instance.new("Part")
i269.Name = "body_geom"
i269.Size = Vector3.new(3.4415522,3.8932,3.000042)
i269.CFrame = cf(-0.000000012805685,1003.24646,7.800036,1,0,0,0,1,0,0,0,1)
i269:SetAttribute("__mesh", true)
i269.Parent = i268
i268.Parent = i267
i267.Parent = i266
local i270 = Instance.new("Model")
i270.Name = "Altar"
i270.WorldPivot = cf(-7.803052,1001.7979,0.0050969124,-0.00000004371139,0,1,0,1,0,-1,0,-0.00000004371139)
-- ScaleFactor Altar 0.9166666
local i271 = Instance.new("Model")
i271.Name = "body"
i271.WorldPivot = cf(-7.803052,1001.7979,0.0050969124,-0.00000004371139,0,1,0,1,0,-1,0,-0.00000004371139)
-- ScaleFactor body 0.9166666
local i272 = Instance.new("Part")
i272.Name = "body_geom"
i272.Size = Vector3.new(3.9120357,2.9884946,2.2)
i272.CFrame = cf(-7.8000307,1001.7942,-0.000000009778887,-0.00000004371139,0,1,0,1,0,-1,0,-0.00000004371139)
i272:SetAttribute("__mesh", true)
i272.Parent = i271
i271.Parent = i270
i270.Parent = i266
local i273 = Instance.new("Model")
i273.Name = "Censer_L"
i273.WorldPivot = cf(-3.2018414,1001.44836,5.2968264,1,0,0,0,1,0,0,0,1)
-- ScaleFactor Censer_L 0.8333333
local i274 = Instance.new("Model")
i274.Name = "body"
i274.WorldPivot = cf(-3.2018414,1001.44836,5.2968264,1,0,0,0,1,0,0,0,1)
-- ScaleFactor body 0.8333333
local i275 = Instance.new("Part")
i275.Name = "body_geom"
i275.Size = Vector3.new(2,2.297013,1.5575695)
i275.CFrame = cf(-3.2000003,1001.4485,5.2999797,1,0,0,0,1,0,0,0,1)
i275:SetAttribute("__mesh", true)
i275.Parent = i274
i274.Parent = i273
i273.Parent = i266
local i277 = Instance.new("Model")
i277.Name = "Censer_R"
i277.WorldPivot = cf(3.1981587,1001.44836,5.2968264,1,0,0,0,1,0,0,0,1)
-- ScaleFactor Censer_R 0.8333333
local i278 = Instance.new("Model")
i278.Name = "body"
i278.WorldPivot = cf(3.1981587,1001.44836,5.2968264,1,0,0,0,1,0,0,0,1)
-- ScaleFactor body 0.8333333
local i279 = Instance.new("Part")
i279.Name = "body_geom"
i279.Size = Vector3.new(2,2.297013,1.5575695)
i279.CFrame = cf(3.1999998,1001.4485,5.2999797,1,0,0,0,1,0,0,0,1)
i279:SetAttribute("__mesh", true)
i279.Parent = i278
i278.Parent = i277
i277.Parent = i266
local i281 = Instance.new("Model")
i281.Name = "Lantern"
i281.WorldPivot = cf(-8.101185,1002.145,7.896338,1,0,0,0,1,0,0,0,1)
-- ScaleFactor Lantern 0.8750429
local i282 = Instance.new("Model")
i282.Name = "body"
i282.WorldPivot = cf(-8.101185,1002.145,7.896338,1,0,0,0,1,0,0,0,1)
-- ScaleFactor body 0.8750429
local i283 = Instance.new("Part")
i283.Name = "body_geom"
i283.Size = Vector3.new(1.3970476,3.6829803,1.4000685)
i283.CFrame = cf(-8.1,1002.1415,7.8999696,1,0,0,0,1,0,0,0,1)
i283:SetAttribute("__mesh", true)
i283.Parent = i282
i282.Parent = i281
i281.Parent = i266
local i285 = Instance.new("Model")
i285.Name = "Lantern"
i285.WorldPivot = cf(8.098816,1002.145,7.896338,1,0,0,0,1,0,0,0,1)
-- ScaleFactor Lantern 0.8750429
local i286 = Instance.new("Model")
i286.Name = "body"
i286.WorldPivot = cf(8.098816,1002.145,7.896338,1,0,0,0,1,0,0,0,1)
-- ScaleFactor body 0.8750429
local i287 = Instance.new("Part")
i287.Name = "body_geom"
i287.Size = Vector3.new(1.3970476,3.6829803,1.4000685)
i287.CFrame = cf(8.1,1002.1415,7.8999696,1,0,0,0,1,0,0,0,1)
i287:SetAttribute("__mesh", true)
i287.Parent = i286
i286.Parent = i285
i285.Parent = i266
local i289 = Instance.new("Model")
i289.Name = "Lantern"
i289.WorldPivot = cf(-8.101185,1002.145,-7.703662,1,0,0,0,1,0,0,0,1)
-- ScaleFactor Lantern 0.8750429
local i290 = Instance.new("Model")
i290.Name = "body"
i290.WorldPivot = cf(-8.101185,1002.145,-7.703662,1,0,0,0,1,0,0,0,1)
-- ScaleFactor body 0.8750429
local i291 = Instance.new("Part")
i291.Name = "body_geom"
i291.Size = Vector3.new(1.3970476,3.6829803,1.4000685)
i291.CFrame = cf(-8.1,1002.1415,-7.7000303,1,0,0,0,1,0,0,0,1)
i291:SetAttribute("__mesh", true)
i291.Parent = i290
i290.Parent = i289
i289.Parent = i266
local i293 = Instance.new("Model")
i293.Name = "Lantern"
i293.WorldPivot = cf(8.098816,1002.145,-7.703662,1,0,0,0,1,0,0,0,1)
-- ScaleFactor Lantern 0.8750429
local i294 = Instance.new("Model")
i294.Name = "body"
i294.WorldPivot = cf(8.098816,1002.145,-7.703662,1,0,0,0,1,0,0,0,1)
-- ScaleFactor body 0.8750429
local i295 = Instance.new("Part")
i295.Name = "body_geom"
i295.Size = Vector3.new(1.3970476,3.6829803,1.4000685)
i295.CFrame = cf(8.1,1002.1415,-7.7000303,1,0,0,0,1,0,0,0,1)
i295:SetAttribute("__mesh", true)
i295.Parent = i294
i294.Parent = i293
i293.Parent = i266
local i297 = Instance.new("Model")
i297.Name = "Gong"
i297.WorldPivot = cf(-7.504459,1001.772,5.299798,0.70710677,0,0.70710677,0,1,0,-0.70710677,0,0.70710677)
-- ScaleFactor Gong 0.75001836
local i298 = Instance.new("Model")
i298.Name = "body"
i298.WorldPivot = cf(-7.504459,1001.772,5.299798,0.70710677,0,0.70710677,0,1,0,-0.70710677,0,0.70710677)
-- ScaleFactor body 0.75001836
local i299 = Instance.new("Part")
i299.Name = "body_geom"
i299.Size = Vector3.new(3.0000734,2.9408648,1.1954778)
i299.CFrame = cf(-7.4999995,1001.7704,5.3,0.70710677,0,0.70710677,0,1,0,-0.70710677,0,0.70710677)
i299:SetAttribute("__mesh", true)
i299.Parent = i298
i298.Parent = i297
i297.Parent = i266
local i300 = Instance.new("Part")
i300.Name = "Dais"
i300.Size = Vector3.new(8,1,3)
i300.CFrame = cf(0,1000.8,7.5,1,0,0,0,1,0,0,0,1)
i300:SetAttribute("__mesh", false)
i300.Parent = i266
local i301 = Instance.new("Part")
i301.Name = "DaisStep"
i301.Size = Vector3.new(6,0.5,0.9)
i301.CFrame = cf(0,1000.55,5.55,1,0,0,0,1,0,0,0,1)
i301:SetAttribute("__mesh", false)
i301.Parent = i266
local i302 = Instance.new("Part")
i302.Name = "Carpet"
i302.Size = Vector3.new(3,0.08,13.6)
i302.CFrame = cf(0,1000.34,-1.6,1,0,0,0,1,0,0,0,1)
i302:SetAttribute("__mesh", false)
i302.Parent = i266
local i303 = Instance.new("Part")
i303.Name = "ScreenPanel"
i303.Size = Vector3.new(1.4,4.6,0.12)
i303.CFrame = cf(8.3,1002.6,-2.1,0.20791166,0,-0.9781476,0,1,0,0.9781476,0,0.20791166)
i303:SetAttribute("__mesh", false)
i303.Parent = i266
local i304 = Instance.new("Part")
i304.Name = "ScreenFrame"
i304.Size = Vector3.new(0.14,4.7,0.18)
i304.CFrame = cf(8.154462,1002.6,-2.7847033,0.20791166,0,-0.9781476,0,1,0,0.9781476,0,0.20791166)
i304:SetAttribute("__mesh", false)
i304.Parent = i266
local i305 = Instance.new("Part")
i305.Name = "ScreenFrame"
i305.Size = Vector3.new(0.14,4.7,0.18)
i305.CFrame = cf(8.4455385,1002.6,-1.4152966,0.20791166,0,-0.9781476,0,1,0,0.9781476,0,0.20791166)
i305:SetAttribute("__mesh", false)
i305.Parent = i266
local i306 = Instance.new("Part")
i306.Name = "ScreenFrame"
i306.Size = Vector3.new(1.5,0.14,0.18)
i306.CFrame = cf(8.3,1004.89996,-2.1,0.20791166,0,-0.9781476,0,1,0,0.9781476,0,0.20791166)
i306:SetAttribute("__mesh", false)
i306.Parent = i266
local i307 = Instance.new("Part")
i307.Name = "ScreenPanel"
i307.Size = Vector3.new(1.4,4.6,0.12)
i307.CFrame = cf(8.3,1002.6,-0.7,-0.20791174,0,-0.9781476,0,1,0,0.9781476,0,-0.20791174)
i307:SetAttribute("__mesh", false)
i307.Parent = i266
local i308 = Instance.new("Part")
i308.Name = "ScreenFrame"
i308.Size = Vector3.new(0.14,4.7,0.18)
i308.CFrame = cf(8.4455385,1002.6,-1.3847034,-0.20791174,0,-0.9781476,0,1,0,0.9781476,0,-0.20791174)
i308:SetAttribute("__mesh", false)
i308.Parent = i266
local i309 = Instance.new("Part")
i309.Name = "ScreenFrame"
i309.Size = Vector3.new(0.14,4.7,0.18)
i309.CFrame = cf(8.154462,1002.6,-0.015296638,-0.20791174,0,-0.9781476,0,1,0,0.9781476,0,-0.20791174)
i309:SetAttribute("__mesh", false)
i309.Parent = i266
local i310 = Instance.new("Part")
i310.Name = "ScreenFrame"
i310.Size = Vector3.new(1.5,0.14,0.18)
i310.CFrame = cf(8.3,1004.89996,-0.7,-0.20791174,0,-0.9781476,0,1,0,0.9781476,0,-0.20791174)
i310:SetAttribute("__mesh", false)
i310.Parent = i266
local i311 = Instance.new("Part")
i311.Name = "ScreenPanel"
i311.Size = Vector3.new(1.4,4.6,0.12)
i311.CFrame = cf(8.3,1002.6,0.7,0.20791166,0,-0.9781476,0,1,0,0.9781476,0,0.20791166)
i311:SetAttribute("__mesh", false)
i311.Parent = i266
local i312 = Instance.new("Part")
i312.Name = "ScreenFrame"
i312.Size = Vector3.new(0.14,4.7,0.18)
i312.CFrame = cf(8.154462,1002.6,0.015296638,0.20791166,0,-0.9781476,0,1,0,0.9781476,0,0.20791166)
i312:SetAttribute("__mesh", false)
i312.Parent = i266
local i313 = Instance.new("Part")
i313.Name = "ScreenFrame"
i313.Size = Vector3.new(0.14,4.7,0.18)
i313.CFrame = cf(8.4455385,1002.6,1.3847034,0.20791166,0,-0.9781476,0,1,0,0.9781476,0,0.20791166)
i313:SetAttribute("__mesh", false)
i313.Parent = i266
local i314 = Instance.new("Part")
i314.Name = "ScreenFrame"
i314.Size = Vector3.new(1.5,0.14,0.18)
i314.CFrame = cf(8.3,1004.89996,0.7,0.20791166,0,-0.9781476,0,1,0,0.9781476,0,0.20791166)
i314:SetAttribute("__mesh", false)
i314.Parent = i266
local i315 = Instance.new("Part")
i315.Name = "ScreenPanel"
i315.Size = Vector3.new(1.4,4.6,0.12)
i315.CFrame = cf(8.3,1002.6,2.1,-0.20791174,0,-0.9781476,0,1,0,0.9781476,0,-0.20791174)
i315:SetAttribute("__mesh", false)
i315.Parent = i266
local i316 = Instance.new("Part")
i316.Name = "ScreenFrame"
i316.Size = Vector3.new(0.14,4.7,0.18)
i316.CFrame = cf(8.4455385,1002.6,1.4152966,-0.20791174,0,-0.9781476,0,1,0,0.9781476,0,-0.20791174)
i316:SetAttribute("__mesh", false)
i316.Parent = i266
local i317 = Instance.new("Part")
i317.Name = "ScreenFrame"
i317.Size = Vector3.new(0.14,4.7,0.18)
i317.CFrame = cf(8.154462,1002.6,2.7847033,-0.20791174,0,-0.9781476,0,1,0,0.9781476,0,-0.20791174)
i317:SetAttribute("__mesh", false)
i317.Parent = i266
local i318 = Instance.new("Part")
i318.Name = "ScreenFrame"
i318.Size = Vector3.new(1.5,0.14,0.18)
i318.CFrame = cf(8.3,1004.89996,2.1,-0.20791174,0,-0.9781476,0,1,0,0.9781476,0,-0.20791174)
i318:SetAttribute("__mesh", false)
i318.Parent = i266
i266.Parent = store
local i319 = Instance.new("Model")
i319.Name = "Pirates_Barracks"
i319.WorldPivot = cf(-0.025127888,384.96173,-1190.5651,1,0,0,0,1,0,0,0,1)
i319:SetAttribute("DoorArch", "-4.4,4.4,7.8,0.5")
i319:SetAttribute("Fit", 1.25)
i319:SetAttribute("RoomRect", "0.1596,0.8396,0.2571,0.7435")
i319:SetAttribute("Yaw", 180.0)
local i320 = Instance.new("Model")
i320.Name = "walls"
i320.WorldPivot = cf(-0.025127888,384.96173,-1190.5651,1,0,0,0,1,0,0,0,1)
local i321 = Instance.new("Part")
i321.Name = "walls_geom"
i321.Size = Vector3.new(29.340218,18.595802,23.763277)
i321.CFrame = cf(0.00000016689302,384.22726,-1190.5273,1,0,0,0,1,0,0,0,1)
i321:SetAttribute("__mesh", true)
i321.Parent = i320
i320.Parent = i319
local i322 = Instance.new("Model")
i322.Name = "roof"
i322.WorldPivot = cf(-0.025127888,384.96173,-1190.5651,1,0,0,0,1,0,0,0,1)
local i323 = Instance.new("Part")
i323.Name = "roof_geom"
i323.Size = Vector3.new(27.762817,4.9472227,18.777468)
i323.CFrame = cf(0.044575263,392.45575,-1190.5684,1,0,0,0,1,0,0,0,1)
i323:SetAttribute("__mesh", true)
i323.Parent = i322
i322.Parent = i319
local i324 = Instance.new("Model")
i324.Name = "door"
i324.WorldPivot = cf(-0.025127888,384.96173,-1190.5651,1,0,0,0,1,0,0,0,1)
local i325 = Instance.new("Part")
i325.Name = "door_geom"
i325.Size = Vector3.new(12.200275,8.9363365,1.1709414)
i325.CFrame = cf(0.09679208,379.42502,-1198.5186,1,0,0,0,1,0,0,0,1)
i325:SetAttribute("__mesh", true)
i325.Parent = i324
i324.Parent = i319
i319.Parent = store
local i326 = Instance.new("Model")
i326.Name = "Pirates_Citadel"
i326.WorldPivot = cf(-0.011346817,384.94537,-1190.5532,1,0,0,0,1,0,0,0,1)
i326:SetAttribute("DoorArch", "-3.2,3.2,14,0.5")
i326:SetAttribute("RoofAt", 0.8390849917240334)
i326:SetAttribute("RoomRect", "0.1088,0.8915,0.1627,0.8677")
i326:SetAttribute("Yaw", 0.0)
local i327 = Instance.new("Model")
i327.Name = "keep"
i327.WorldPivot = cf(-0.011346817,384.94537,-1190.5532,1,0,0,0,1,0,0,0,1)
local i328 = Instance.new("Part")
i328.Name = "keep_geom"
i328.Size = Vector3.new(28,39.123077,26.6)
i328.CFrame = cf(0,384.92032,-1190.5275,1,0,0,0,1,0,0,0,1)
i328:SetAttribute("__mesh", true)
i328.Parent = i327
i327.Parent = i326
local i329 = Instance.new("Model")
i329.Name = "door"
i329.WorldPivot = cf(-0.011346817,384.94537,-1190.5532,1,0,0,0,1,0,0,0,1)
local i330 = Instance.new("Part")
i330.Name = "door_geom"
i330.Size = Vector3.new(8.53827,21.430468,3.435246)
i330.CFrame = cf(0.0085811615,376.62003,-1199.8132,1,0,0,0,1,0,0,0,1)
i330:SetAttribute("__mesh", true)
i330.Parent = i329
i329.Parent = i326
i326.Parent = store
local i331 = Instance.new("Model")
i331.Name = "Pirates_Barracks_Interior"
i331.WorldPivot = cf(0,1000,0,1,0,0,0,1,0,0,0,1)
local i332 = Instance.new("Model")
i332.Name = "Hammock_L"
i332.WorldPivot = cf(-8.603296,1001.0348,0.6021539,-0.00000004371139,0,1,0,1,0,-1,0,-0.00000004371139)
local i333 = Instance.new("Model")
i333.Name = "body"
i333.WorldPivot = cf(-8.603296,1001.0348,0.6021539,-0.00000004371139,0,1,0,1,0,-1,0,-0.00000004371139)
local i334 = Instance.new("Part")
i334.Name = "body_geom"
i334.Size = Vector3.new(0.8648296,1.4636286,2)
i334.CFrame = cf(-8.6,1001.0318,0.6,-0.00000004371139,0,1,0,1,0,-1,0,-0.00000004371139)
i334:SetAttribute("__mesh", true)
i334.Parent = i333
i333.Parent = i332
i332.Parent = i331
local i335 = Instance.new("Model")
i335.Name = "Hammock_R"
i335.WorldPivot = cf(8.5967045,1001.0348,0.6021539,-0.00000004371139,0,1,0,1,0,-1,0,-0.00000004371139)
local i336 = Instance.new("Model")
i336.Name = "body"
i336.WorldPivot = cf(8.5967045,1001.0348,0.6021539,-0.00000004371139,0,1,0,1,0,-1,0,-0.00000004371139)
local i337 = Instance.new("Part")
i337.Name = "body_geom"
i337.Size = Vector3.new(0.8648296,1.4636286,2)
i337.CFrame = cf(8.6,1001.0318,0.6,-0.00000004371139,0,1,0,1,0,-1,0,-0.00000004371139)
i337:SetAttribute("__mesh", true)
i337.Parent = i336
i336.Parent = i335
i335.Parent = i331
local i338 = Instance.new("Model")
i338.Name = "MapTable"
i338.WorldPivot = cf(-0.003726244,1001.9014,3.4957275,1,0,0,0,1,0,0,0,1)
-- ScaleFactor MapTable 0.9404621
local i339 = Instance.new("Model")
i339.Name = "body"
i339.WorldPivot = cf(-0.003726244,1001.9014,3.4957275,1,0,0,0,1,0,0,0,1)
-- ScaleFactor body 0.9404621
local i340 = Instance.new("Part")
i340.Name = "body_geom"
i340.Size = Vector3.new(4.656742,3.1975713,3.2001567)
i340.CFrame = cf(0.000056969468,1001.89874,3.4999752,1,0,0,0,1,0,0,0,1)
i340:SetAttribute("__mesh", true)
i340.Parent = i339
i339.Parent = i338
i338.Parent = i331
local i342 = Instance.new("Model")
i342.Name = "Barrels_L"
i342.WorldPivot = cf(-8.001395,1001.57385,4.4935303,1,0,0,0,1,0,0,0,1)
local i343 = Instance.new("Model")
i343.Name = "body"
i343.WorldPivot = cf(-8.001395,1001.57385,4.4935303,1,0,0,0,1,0,0,0,1)
local i344 = Instance.new("Part")
i344.Name = "body_geom"
i344.Size = Vector3.new(2.1987524,2.549724,1.9999999)
i344.CFrame = cf(-7.999973,1001.5748,4.5,1,0,0,0,1,0,0,0,1)
i344:SetAttribute("__mesh", true)
i344.Parent = i343
i343.Parent = i342
i342.Parent = i331
local i345 = Instance.new("Model")
i345.Name = "Barrels_R"
i345.WorldPivot = cf(8.001395,1001.57385,4.5064697,-1,0,-0.00000008742278,0,1,0,0.00000008742278,0,-1)
local i346 = Instance.new("Model")
i346.Name = "body"
i346.WorldPivot = cf(8.001395,1001.57385,4.5064697,-1,0,-0.00000008742278,0,1,0,0.00000008742278,0,-1)
local i347 = Instance.new("Part")
i347.Name = "body_geom"
i347.Size = Vector3.new(2.1987524,2.549724,1.9999999)
i347.CFrame = cf(7.999973,1001.5748,4.5,-1,0,-0.00000008742278,0,1,0,0.00000008742278,0,-1)
i347:SetAttribute("__mesh", true)
i347.Parent = i346
i346.Parent = i345
i345.Parent = i331
local i348 = Instance.new("Model")
i348.Name = "Lantern_L"
i348.WorldPivot = cf(-9.003013,1001.9918,-4.498169,1,0,0,0,1,0,0,0,1)
-- ScaleFactor Lantern_L 0.9285714
local i349 = Instance.new("Model")
i349.Name = "body"
i349.WorldPivot = cf(-9.003013,1001.9918,-4.498169,1,0,0,0,1,0,0,0,1)
-- ScaleFactor body 0.9285714
local i350 = Instance.new("Part")
i350.Name = "body_geom"
i350.Size = Vector3.new(0.96250796,3.3785706,1.3)
i350.CFrame = cf(-8.999989,1001.9893,-4.4999824,1,0,0,0,1,0,0,0,1)
i350:SetAttribute("__mesh", true)
i350.Parent = i349
i349.Parent = i348
i348.Parent = i331
local i352 = Instance.new("Model")
i352.Name = "Lantern_R"
i352.WorldPivot = cf(8.996987,1001.9918,-4.498169,1,0,0,0,1,0,0,0,1)
-- ScaleFactor Lantern_R 0.9285714
local i353 = Instance.new("Model")
i353.Name = "body"
i353.WorldPivot = cf(8.996987,1001.9918,-4.498169,1,0,0,0,1,0,0,0,1)
-- ScaleFactor body 0.9285714
local i354 = Instance.new("Part")
i354.Name = "body_geom"
i354.Size = Vector3.new(0.96250796,3.3785706,1.3)
i354.CFrame = cf(9.000011,1001.9893,-4.4999824,1,0,0,0,1,0,0,0,1)
i354:SetAttribute("__mesh", true)
i354.Parent = i353
i353.Parent = i352
i352.Parent = i331
local i356 = Instance.new("Model")
i356.Name = "Cannon"
i356.WorldPivot = cf(-4.6024375,1001.0713,4.2973146,1,0,0,0,1,0,0,0,1)
-- ScaleFactor Cannon 1.0000122
local i357 = Instance.new("Model")
i357.Name = "body"
i357.WorldPivot = cf(-4.6024375,1001.0713,4.2973146,1,0,0,0,1,0,0,0,1)
-- ScaleFactor body 1.0000122
local i358 = Instance.new("Part")
i358.Name = "body_geom"
i358.Size = Vector3.new(0.70905215,1.5372933,2.0000243)
i358.CFrame = cf(-4.6,1001.0686,4.3,1,0,0,0,1,0,0,0,1)
i358:SetAttribute("__mesh", true)
i358.Parent = i357
i357.Parent = i356
i356.Parent = i331
i331.Parent = store
local i359 = Instance.new("Model")
i359.Name = "Pirates_Citadel_Interior"
i359.WorldPivot = cf(0,1000,0,1,0,0,0,1,0,0,0,1)
local i360 = Instance.new("Model")
i360.Name = "Throne"
i360.WorldPivot = cf(-0.0065994263,1003.7068,8.300855,1,0,0,0,1,0,0,0,1)
-- ScaleFactor Throne 0.93752116
local i361 = Instance.new("Model")
i361.Name = "body"
i361.WorldPivot = cf(-0.0065994263,1003.7068,8.300855,1,0,0,0,1,0,0,0,1)
-- ScaleFactor body 0.93752116
local i362 = Instance.new("Part")
i362.Name = "body_geom"
i362.Size = Vector3.new(2.714373,4.7995076,3.000068)
i362.CFrame = cf(-0.000000037252903,1003.6997,8.300054,1,0,0,0,1,0,0,0,1)
i362:SetAttribute("__mesh", true)
i362.Parent = i361
i361.Parent = i360
i360.Parent = i359
local i363 = Instance.new("Model")
i363.Name = "Wheel"
i363.WorldPivot = cf(-9.008048,1002.2527,7.1977396,0.8660254,0,0.5,0,1,0,-0.5,0,0.8660254)
-- ScaleFactor Wheel 0.9375
local i364 = Instance.new("Model")
i364.Name = "body"
i364.WorldPivot = cf(-9.008048,1002.2527,7.1977396,0.8660254,0,0.5,0,1,0,-0.5,0,0.8660254)
-- ScaleFactor body 0.9375
local i365 = Instance.new("Part")
i365.Name = "body_geom"
i365.Size = Vector3.new(3.4213266,3.8934758,1.5)
i365.CFrame = cf(-9.000015,1002.2467,7.1999736,0.8660254,0,0.5,0,1,0,-0.5,0,0.8660254)
i365:SetAttribute("__mesh", true)
i365.Parent = i364
i364.Parent = i363
i363.Parent = i359
local i366 = Instance.new("Model")
i366.Name = "Gold_L"
i366.WorldPivot = cf(-3.6044848,1001.4014,5.596956,0.9396926,0,0.34202012,0,1,0,-0.34202012,0,0.9396926)
-- ScaleFactor Gold_L 0.9166666
local i367 = Instance.new("Model")
i367.Name = "body"
i367.WorldPivot = cf(-3.6044848,1001.4014,5.596956,0.9396926,0,0.34202012,0,1,0,-0.34202012,0,0.9396926)
-- ScaleFactor body 0.9166666
local i368 = Instance.new("Part")
i368.Name = "body_geom"
i368.Size = Vector3.new(2.1708117,2.2,1.7888421)
i368.CFrame = cf(-3.6000354,1001.4,5.5999804,0.9396926,0,0.34202012,0,1,0,-0.34202012,0,0.9396926)
i368:SetAttribute("__mesh", true)
i368.Parent = i367
i367.Parent = i366
i366.Parent = i359
local i370 = Instance.new("Model")
i370.Name = "Gold_R"
i370.WorldPivot = cf(3.598521,1001.4014,5.594785,0.9396926,0,-0.34202012,0,1,0,0.34202012,0,0.9396926)
-- ScaleFactor Gold_R 0.9166666
local i371 = Instance.new("Model")
i371.Name = "body"
i371.WorldPivot = cf(3.598521,1001.4014,5.594785,0.9396926,0,-0.34202012,0,1,0,0.34202012,0,0.9396926)
-- ScaleFactor body 0.9166666
local i372 = Instance.new("Part")
i372.Name = "body_geom"
i372.Size = Vector3.new(2.1708117,2.2,1.7888421)
i372.CFrame = cf(3.5999854,1001.4,5.599962,0.9396926,0,-0.34202012,0,1,0,0.34202012,0,0.9396926)
i372:SetAttribute("__mesh", true)
i372.Parent = i371
i371.Parent = i370
i370.Parent = i359
local i374 = Instance.new("Model")
i374.Name = "MapTable"
i374.WorldPivot = cf(8.604273,1001.9014,-0.0037262437,-0.00000004371139,0,-1,0,1,0,1,0,-0.00000004371139)
-- ScaleFactor MapTable 0.9404621
local i375 = Instance.new("Model")
i375.Name = "body"
i375.WorldPivot = cf(8.604273,1001.9014,-0.0037262437,-0.00000004371139,0,-1,0,1,0,1,0,-0.00000004371139)
-- ScaleFactor body 0.9404621
local i376 = Instance.new("Part")
i376.Name = "body_geom"
i376.Size = Vector3.new(4.656742,3.1975713,3.2001567)
i376.CFrame = cf(8.600025,1001.89874,0.000056969468,-0.00000004371139,0,-1,0,1,0,1,0,-0.00000004371139)
i376:SetAttribute("__mesh", true)
i376.Parent = i375
i375.Parent = i374
i374.Parent = i359
local i377 = Instance.new("Model")
i377.Name = "Barrels"
i377.WorldPivot = cf(-9.20647,1001.57385,-7.3986044,-0.00000004371139,0,1,0,1,0,-1,0,-0.00000004371139)
local i378 = Instance.new("Model")
i378.Name = "body"
i378.WorldPivot = cf(-9.20647,1001.57385,-7.3986044,-0.00000004371139,0,1,0,1,0,-1,0,-0.00000004371139)
local i379 = Instance.new("Part")
i379.Name = "body_geom"
i379.Size = Vector3.new(2.1987524,2.549724,1.9999999)
i379.CFrame = cf(-9.2,1001.5748,-7.400027,-0.00000004371139,0,1,0,1,0,-1,0,-0.00000004371139)
i379:SetAttribute("__mesh", true)
i379.Parent = i378
i378.Parent = i377
i377.Parent = i359
local i380 = Instance.new("Model")
i380.Name = "Lantern"
i380.WorldPivot = cf(-10.003013,1001.9918,8.401831,1,0,0,0,1,0,0,0,1)
-- ScaleFactor Lantern 0.9285714
local i381 = Instance.new("Model")
i381.Name = "body"
i381.WorldPivot = cf(-10.003013,1001.9918,8.401831,1,0,0,0,1,0,0,0,1)
-- ScaleFactor body 0.9285714
local i382 = Instance.new("Part")
i382.Name = "body_geom"
i382.Size = Vector3.new(0.96250796,3.3785706,1.3)
i382.CFrame = cf(-9.999989,1001.9893,8.400017,1,0,0,0,1,0,0,0,1)
i382:SetAttribute("__mesh", true)
i382.Parent = i381
i381.Parent = i380
i380.Parent = i359
local i384 = Instance.new("Model")
i384.Name = "Lantern"
i384.WorldPivot = cf(9.996987,1001.9918,8.401831,1,0,0,0,1,0,0,0,1)
-- ScaleFactor Lantern 0.9285714
local i385 = Instance.new("Model")
i385.Name = "body"
i385.WorldPivot = cf(9.996987,1001.9918,8.401831,1,0,0,0,1,0,0,0,1)
-- ScaleFactor body 0.9285714
local i386 = Instance.new("Part")
i386.Name = "body_geom"
i386.Size = Vector3.new(0.96250796,3.3785706,1.3)
i386.CFrame = cf(10.000011,1001.9893,8.400017,1,0,0,0,1,0,0,0,1)
i386:SetAttribute("__mesh", true)
i386.Parent = i385
i385.Parent = i384
i384.Parent = i359
local i388 = Instance.new("Model")
i388.Name = "Lantern"
i388.WorldPivot = cf(-10.003013,1001.9918,-8.198169,1,0,0,0,1,0,0,0,1)
-- ScaleFactor Lantern 0.9285714
local i389 = Instance.new("Model")
i389.Name = "body"
i389.WorldPivot = cf(-10.003013,1001.9918,-8.198169,1,0,0,0,1,0,0,0,1)
-- ScaleFactor body 0.9285714
local i390 = Instance.new("Part")
i390.Name = "body_geom"
i390.Size = Vector3.new(0.96250796,3.3785706,1.3)
i390.CFrame = cf(-9.999989,1001.9893,-8.199983,1,0,0,0,1,0,0,0,1)
i390:SetAttribute("__mesh", true)
i390.Parent = i389
i389.Parent = i388
i388.Parent = i359
local i392 = Instance.new("Model")
i392.Name = "Lantern"
i392.WorldPivot = cf(9.996987,1001.9918,-8.198169,1,0,0,0,1,0,0,0,1)
-- ScaleFactor Lantern 0.9285714
local i393 = Instance.new("Model")
i393.Name = "body"
i393.WorldPivot = cf(9.996987,1001.9918,-8.198169,1,0,0,0,1,0,0,0,1)
-- ScaleFactor body 0.9285714
local i394 = Instance.new("Part")
i394.Name = "body_geom"
i394.Size = Vector3.new(0.96250796,3.3785706,1.3)
i394.CFrame = cf(10.000011,1001.9893,-8.199983,1,0,0,0,1,0,0,0,1)
i394:SetAttribute("__mesh", true)
i394.Parent = i393
i393.Parent = i392
i392.Parent = i359
local i396 = Instance.new("Part")
i396.Name = "Dais"
i396.Size = Vector3.new(8,1,3)
i396.CFrame = cf(0,1000.8,8,1,0,0,0,1,0,0,0,1)
i396:SetAttribute("__mesh", false)
i396.Parent = i359
local i397 = Instance.new("Part")
i397.Name = "DaisStep"
i397.Size = Vector3.new(6,0.5,0.9)
i397.CFrame = cf(0,1000.55,6.05,1,0,0,0,1,0,0,0,1)
i397:SetAttribute("__mesh", false)
i397.Parent = i359
local i398 = Instance.new("Part")
i398.Name = "Carpet"
i398.Size = Vector3.new(3,0.08,14.6)
i398.CFrame = cf(0,1000.34,-1.6,1,0,0,0,1,0,0,0,1)
i398:SetAttribute("__mesh", false)
i398.Parent = i359
i359.Parent = store
end