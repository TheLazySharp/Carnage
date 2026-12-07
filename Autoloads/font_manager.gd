extends Node

enum types {
	DEFAUT,TITLE,TITLE_LOW,
	MENU,MENU_FOCUS,MENU_PRESSED,MENU_HOVER,
	BUTTON,BUTTON_FOCUS,BUTTON_PRESSED,BUTTON_HOVER,
	TEXT_18,TEXT_TITLE,TEXT_TITLE_LOW,TEXT_24,TEXT_16,TEXT_24_Y,
	UX,UX_M,UX_S,UX_XS,UX_S_YELLOW,UX_M_YELLOW,UX_HUD_YELLOW,
	VFX, VFX_SMALL,
	SOLD_OUT,
	TIMER, READY, COMBO
}

const BUTTON_ICON = preload("uid://bqlx6iu4ihme6")
const OXANIUM = preload("uid://clqmp3rgaclrm")
const VGA_NEW_TEXT = preload("uid://bdu4c4fpbnfq1")
const CARNAGE = preload("uid://cphq4tli08ehr")
const COMBO = preload("uid://kgitlfu8ltvm")


var button_H_sep : int = 8

var purple : Color = Color(0.686, 0.067, 0.435)
var dark_yellow : Color = Color("ffc600ff")
var UX_outline : int = 8
var UX_color : Color = Color.BLACK
var fresh_blood : Color = Color(0.929, 0.0, 0.0)
var rotten_blood : Color = Color(0.263, 0.0, 0.016)


var background_color : Color = Color("080503")

var FONTS : Dictionary = {
	types.TITLE:[VGA_NEW_TEXT,72,dark_yellow],
	types.TITLE_LOW:[VGA_NEW_TEXT,64,dark_yellow],
	
	types.TIMER:[CARNAGE,16,Color.WHITE],
	types.READY:[CARNAGE,32,Color.WHITE],
	types.COMBO:[COMBO,32,Color.WHITE],
	
	types.MENU:[VGA_NEW_TEXT,48,Color.WHITE],
	types.MENU_FOCUS:[VGA_NEW_TEXT,48,dark_yellow],
	types.MENU_PRESSED:[VGA_NEW_TEXT,48,dark_yellow],
	types.MENU_HOVER:[VGA_NEW_TEXT,48,dark_yellow],
	
	types.BUTTON:[VGA_NEW_TEXT,24,Color.WHITE],
	types.BUTTON_FOCUS:[VGA_NEW_TEXT,24,dark_yellow],
	types.BUTTON_PRESSED:[VGA_NEW_TEXT,24,dark_yellow],
	types.BUTTON_HOVER:[VGA_NEW_TEXT,24,dark_yellow],
	
	types.TEXT_TITLE:[VGA_NEW_TEXT,40,Color.WHITE],
	types.TEXT_TITLE_LOW:[VGA_NEW_TEXT,32,Color.WHITE],
	types.TEXT_18:[VGA_NEW_TEXT,18,Color.WHITE],
	types.TEXT_16:[VGA_NEW_TEXT,16,Color.WHITE],
	types.TEXT_24:[VGA_NEW_TEXT,24,Color.WHITE],
	types.TEXT_24_Y:[VGA_NEW_TEXT,24,dark_yellow],
	
	types.UX:[VGA_NEW_TEXT,54,Color.WHITE],
	types.UX_M:[VGA_NEW_TEXT,48,Color.WHITE],
	types.UX_M_YELLOW:[VGA_NEW_TEXT,48,dark_yellow],
	types.UX_HUD_YELLOW:[VGA_NEW_TEXT,40,dark_yellow],
	types.UX_S:[VGA_NEW_TEXT,20,Color.WHITE],
	types.UX_S_YELLOW:[VGA_NEW_TEXT,20,dark_yellow],
	types.UX_XS:[VGA_NEW_TEXT,16,Color.WHITE],
	
	types.VFX:[OXANIUM,32,dark_yellow],
	types.VFX_SMALL:[OXANIUM,16,dark_yellow],
	
	types.SOLD_OUT:[VGA_NEW_TEXT,38,Color.RED],
}
