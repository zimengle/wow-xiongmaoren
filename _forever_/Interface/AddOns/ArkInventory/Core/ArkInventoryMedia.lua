local function Register( mediatype, key, path )
	
	assert( mediatype, "code issue - mediatype is nil" )
	assert( key, "code issue - key is nil" )
	assert( path, "code issue - path is nil" )

	local ok = true
	
	if path ~= "" and C_UIFileAsset and C_UIFileAsset.IsKnownFile then
		ok = C_UIFileAsset.IsKnownFile( path )
	end

	if ok then
		ArkInventory.Lib.SharedMedia:Register( mediatype, key, path )
	else
		--ArkInventory.OutputWarning( "media not found - ", path )
	end

end

function ArkInventory.RegisterSharedMedia( )
	
	if ArkInventory.Lib.SharedMedia then
		-- all fonts sourced from http://www.fontfreak.com and were specified as freeware, if this is not the case then please let me know and i will remove them from the mod
		
		-- fonts
		Register( ArkInventory.Lib.SharedMedia.MediaType.FONT, "Anime Ace", [[Interface\AddOns\ArkInventory\Fonts\animeace.ttf]] )
		Register( ArkInventory.Lib.SharedMedia.MediaType.FONT, "Designer Block", [[Interface\AddOns\ArkInventory\Fonts\DESIB___.ttf]] )
		Register( ArkInventory.Lib.SharedMedia.MediaType.FONT, "DestructoBeam BB", [[Interface\AddOns\ArkInventory\Fonts\destructobeambb_reg.ttf]] )
		Register( ArkInventory.Lib.SharedMedia.MediaType.FONT, "Dreamspeak", [[Interface\AddOns\ArkInventory\Fonts\dfdrsp__.TTF]] )
		Register( ArkInventory.Lib.SharedMedia.MediaType.FONT, "Drummon", [[Interface\AddOns\ArkInventory\Fonts\Drummon.ttf]] )
		Register( ArkInventory.Lib.SharedMedia.MediaType.FONT, "Dustismo", [[Interface\AddOns\ArkInventory\Fonts\Dustismo.ttf]] )
		Register( ArkInventory.Lib.SharedMedia.MediaType.FONT, "Emblem", [[Interface\AddOns\ArkInventory\Fonts\Emblem.ttf]] )
		Register( ArkInventory.Lib.SharedMedia.MediaType.FONT, "Electrofied", [[Interface\AddOns\ArkInventory\Fonts\electr.ttf]] )
		Register( ArkInventory.Lib.SharedMedia.MediaType.FONT, "SF Diego Sans", [[Interface\AddOns\ArkInventory\Fonts\SF Diego Sans.ttf]] )
		Register( ArkInventory.Lib.SharedMedia.MediaType.FONT, "SF Laundromatic", [[Interface\AddOns\ArkInventory\Fonts\SF Laundromatic.ttf]] )
		Register( ArkInventory.Lib.SharedMedia.MediaType.FONT, "Zekton", [[Interface\AddOns\ArkInventory\Fonts\zekton__.ttf]] )
		
		-- backgrounds
		Register( ArkInventory.Lib.SharedMedia.MediaType.BACKGROUND, "Blizzard Guild Bank", [[Interface\GuildBankFrame\GuildVaultBG.blp]] )
		Register( ArkInventory.Lib.SharedMedia.MediaType.BACKGROUND, "Blizzard Bank 1", [[Interface\BankFrame\BankFrameBackground.blp]] )
		Register( ArkInventory.Lib.SharedMedia.MediaType.BACKGROUND, "Blizzard Bank 2", [[Interface\BankFrame\Bank-Background.blp]] )
		
		-- borders
		Register( ArkInventory.Lib.SharedMedia.MediaType.BORDER, "ArkInventory Square 1", [[Interface\AddOns\ArkInventory\Images\Border-Square-1.tga]] )
		Register( ArkInventory.Lib.SharedMedia.MediaType.BORDER, "ArkInventory Square 2", [[Interface\AddOns\ArkInventory\Images\Border-Square-2.tga]] )
		Register( ArkInventory.Lib.SharedMedia.MediaType.BORDER, "ArkInventory Square 3", [[Interface\AddOns\ArkInventory\Images\Border-Square-3.tga]] )
		Register( ArkInventory.Lib.SharedMedia.MediaType.BORDER, "ArkInventory Tooltip 1", [[Interface\AddOns\ArkInventory\Images\Border-Tooltip-1.tga]] )
		Register( ArkInventory.Lib.SharedMedia.MediaType.BORDER, "ArkInventory Tooltip 2", [[Interface\AddOns\ArkInventory\Images\Border-Tooltip-2.tga]] )
		Register( ArkInventory.Lib.SharedMedia.MediaType.BORDER, "ArkInventory Tooltip 3", [[Interface\AddOns\ArkInventory\Images\Border-Tooltip-3.tga]] )
		
		-- transmog icons
		Register( ArkInventory.Const.SharedMedia.Type.Transmog, "Smiley Face", [[Interface\AddOns\ArkInventory\Images\Transmog-SmileyFace.tga]] )
		Register( ArkInventory.Const.SharedMedia.Type.Transmog, "Square - Solid", [[Interface\AddOns\ArkInventory\Images\Transmog-Square-Solid.tga]] )
		Register( ArkInventory.Const.SharedMedia.Type.Transmog, "Square - Plus", [[Interface\AddOns\ArkInventory\Images\Transmog-Square-Plus.tga]] )
		Register( ArkInventory.Const.SharedMedia.Type.Transmog, "Square - Hollow", [[Interface\AddOns\ArkInventory\Images\Transmog-Square-Hollow.tga]] )
		Register( ArkInventory.Const.SharedMedia.Type.Transmog, "Circle - Solid", [[Interface\AddOns\ArkInventory\Images\Transmog-Circle-Solid.tga]] )
		Register( ArkInventory.Const.SharedMedia.Type.Transmog, "Circle - Plus", [[Interface\AddOns\ArkInventory\Images\Transmog-Circle-Plus.tga]] )
		Register( ArkInventory.Const.SharedMedia.Type.Transmog, "Circle - Hollow", [[Interface\AddOns\ArkInventory\Images\Transmog-Circle-Hollow.tga]] )
		Register( ArkInventory.Const.SharedMedia.Type.Transmog, "Diamond - Solid", [[Interface\AddOns\ArkInventory\Images\Transmog-Diamond-Solid.tga]] )
		Register( ArkInventory.Const.SharedMedia.Type.Transmog, "Diamond - Plus", [[Interface\AddOns\ArkInventory\Images\Transmog-Diamond-Plus.tga]] )
		Register( ArkInventory.Const.SharedMedia.Type.Transmog, "Diamond - Hollow", [[Interface\AddOns\ArkInventory\Images\Transmog-Diamond-Hollow.tga]] )
		Register( ArkInventory.Const.SharedMedia.Type.Transmog, "Tick", [[Interface\AddOns\ArkInventory\Images\Transmog-Tick.tga]] )
		Register( ArkInventory.Const.SharedMedia.Type.Transmog, "Cross", [[Interface\AddOns\ArkInventory\Images\Transmog-Cross.tga]] )
		
		-- empty slot icons
		Register( ArkInventory.Const.SharedMedia.Type.EmptySlot, ArkInventory.Const.SharedMedia.Name.None, "" )
		Register( ArkInventory.Const.SharedMedia.Type.EmptySlot, ArkInventory.Const.SharedMedia.Name.Solid, [[Interface\AddOns\ArkInventory\Images\Transmog-Square-Solid.tga]] )
		Register( ArkInventory.Const.SharedMedia.Type.EmptySlot, "Icon 1", [[Interface\PaperDoll\UI-Backpack-EmptySlot]] )
		Register( ArkInventory.Const.SharedMedia.Type.EmptySlot, "Icon 2", [[Interface\PaperDoll\UI-PaperDoll-Slot-Generic.blp]] )
		Register( ArkInventory.Const.SharedMedia.Type.EmptySlot, "Icon 3", [[Interface\PaperDoll\UI-PaperDoll-Slot-Bag]] )
		Register( ArkInventory.Const.SharedMedia.Type.EmptySlot, "Icon 4", [[Interface\AddOns\ArkInventory\Images\Slot-VoidStorage.tga]] )
--		local atlas = C_Texture.GetAtlasInfo( "warband-bank-slot" )
--		Register( ArkInventory.Const.SharedMedia.Type.EmptySlot, "Icon 5", atlas.file )
		
		
		--refresh media if more are added after mod is loaded
		ArkInventory.Lib.SharedMedia.RegisterCallback( ArkInventory, "LibSharedMedia_Registered", "MediaUpdate" )
		ArkInventory.Lib.SharedMedia.RegisterCallback( ArkInventory, "LibSharedMedia_SetGlobal", "MediaUpdate" )
		
	else
		
		ArkInventory.OutputWarning( "LibSharedMedia not loaded, unable to register shared media" )
		
	end
	
end

local function helper_fontpath( face )
	
	local face = face or ( ArkInventory.db and ArkInventory.db.option.font.face ) or [[Friz Quadrata TT]]
	
	local path = ArkInventory.Lib.SharedMedia:Fetch( ArkInventory.Lib.SharedMedia.MediaType.FONT, face )
	if not path then
		ArkInventory.OutputWarning( "unknown font: ", face )
		path = ArkInventory.Lib.SharedMedia:Fetch( ArkInventory.Lib.SharedMedia.MediaType.FONT, ArkInventory.Const.Font.Face )
		if not path then
			ArkInventory.OutputError( "default font is unknown" )
			return
		end
	end
	
	return path
	
end

local function helper_fontsize( size )
	
	if not size then return end
	
	if type( size ) ~= "number" then
	   -- size can be -1.#QNAN (some invalid number when its first created) so just nil it
		return
	end
	
	local size = math.floor( size + 0.5 )
	
	if size == 0 then
		size = ArkInventory.Const.Font.Height
	elseif size < ArkInventory.Const.Font.MinHeight then
		size = ArkInventory.Const.Font.MinHeight
	elseif size > ArkInventory.Const.Font.MaxHeight then
		size = ArkInventory.Const.Font.MaxHeight
	end
	
	return size
	
end

local function helper_fontinfo( face, size )
	
	local path = helper_fontpath( face )
	local size = helper_fontsize( size )
	
	return path, face, size
	
end

function ArkInventory.MediaObjectFontSet( obj, face, size, reload )
	
	if obj == nil or not ( obj["GetFont"] and obj["SetFont"] ) then
		return
	end
	
	local face = face
	local size = size
	
	local path_old, size_old, flags = obj:GetFont( )
	local path = path_old
	
	if size then
		size = helper_fontsize( size )
	else
		size = helper_fontsize( size_old )
	end
	
	if face then
		path, face = helper_fontinfo( face )
		if not path then
			path = path_old
		end
	end
	
--	if path_old ~= path or size_old ~= size then
		obj:SetFont( path, size, flags )
		--ArkInventory.Output( obj:GetName( ), ":SetFont( ", path, ", ", size, ", ", flags, " )" )
--	end
	
end

function ArkInventory.MediaMenuFontSet( face, size )
	
	local face = face
	local path
	local size = size
	
	if face then
		path = helper_fontpath( face )
	end
	
	if size then
		size = helper_fontsize( size )
	end
	
	ArkInventory.Lib.Dewdrop:SetStandardFont( path, size )
	
end

function ArkInventory.MediaFrameFontSet( frame, face, size, thread_loc )
	
	if frame ~= nil and type( frame ) == "string" then
		frame = _G[frame]
	end
	
	if not frame then return end
	
	local testpath = helper_fontinfo( face, size )
	if not testpath then
		return
	end
	
	for _, obj in pairs( { frame:GetRegions( ) } ) do
		
		if thread_loc then
			ArkInventory.ThreadYield_Window( thread_loc )
		end
		
		ArkInventory.MediaObjectFontSet( obj, face, size )
		
	end
	
	for _, obj in pairs( { frame:GetChildren( ) } ) do
		
		if thread_loc then
			ArkInventory.ThreadYield_Window( thread_loc )
		end
		
		ArkInventory.MediaObjectFontSet( obj, face, size )
		
	end
	
	for _, obj in pairs( { frame:GetChildren( ) } ) do
		ArkInventory.MediaFrameFontSet( obj, face, size, thread_loc )
	end
	
end

function ArkInventory.MediaAllFontSet( face, size )
	
	for loc_id, loc_data in pairs( ArkInventory.Global.Location ) do
		if loc_data.isMapped and loc_data.canView then
			local frame = ArkInventory.Frame_Main_Get( loc_id )
			ArkInventory.MediaFrameFontSet( frame, face, size )
		end
	end
	
	if ArkInventory.Search.frame then
		ArkInventory.MediaFrameFontSet( ARKINV_Search, face, size )
	end
	
	ArkInventory.MediaFrameFontSet( ARKINV_Rules, face, size )
	
	ArkInventory.MediaMenuFontSet( face )
	
end

function ArkInventory.MediaUpdate( )
	if ArkInventory.db then
		ArkInventory.MediaAllFontSet( ArkInventory.db.option.font.face )
		ArkInventory.Frame_Main_Paint_All( )
	end
end


function ArkInventory.MediaFrameDefaultFontSet( frame, thread_loc )
	if ArkInventory.db then
		ArkInventory.MediaFrameFontSet( frame, ArkInventory.db.option.font.face, nil, thread_loc )
	end
end
