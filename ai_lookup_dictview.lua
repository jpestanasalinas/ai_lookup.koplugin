--[[--
ai_lookup_dictview.lua — ventana propia para la entrada de diccionario. Usa el mismo
componente HTML que los diccionarios de KOReader (ScrollHtmlWidget), con CSS
propio, lo que TextViewer no permite.
--]]

local Blitbuffer = require("ffi/blitbuffer")
local ButtonTable = require("ui/widget/buttontable")
local CenterContainer = require("ui/widget/container/centercontainer")
local Device = require("device")
local FrameContainer = require("ui/widget/container/framecontainer")
local Geom = require("ui/geometry")
local GestureRange = require("ui/gesturerange")
local InputContainer = require("ui/widget/container/inputcontainer")
local MovableContainer = require("ui/widget/container/movablecontainer")
local ScrollHtmlWidget = require("ui/widget/scrollhtmlwidget")
local Size = require("ui/size")
local TitleBar = require("ui/widget/titlebar")
local UIManager = require("ui/uimanager")
local VerticalGroup = require("ui/widget/verticalgroup")
local _ = require("ai_lookup_i18n")

local Screen = Device.screen

local DictView = InputContainer:extend{
    title = nil,
    html_body = nil,
    css = nil,
    -- Si se indica, se anade un boton "Copy" que la invoca.
    copy_callback = nil,
    -- Si se indica, se anade un boton "Save as note" que la invoca.
    note_callback = nil,
    -- Si se indica, se anade un boton "Ask again" que cierra la ventana y la
    -- invoca.
    refresh_callback = nil,
}

function DictView:init()
    local screen_w, screen_h = Screen:getWidth(), Screen:getHeight()
    local width = math.min(screen_w, screen_h) - Screen:scaleBySize(30)
    local height = math.floor(screen_h * 0.7)

    if Device:hasKeys() then
        self.key_events.Close = { { Device.input.group.Back } }
    end
    if Device:isTouchDevice() then
        self.ges_events.TapClose = {
            GestureRange:new{
                ges = "tap",
                range = Geom:new{ x = 0, y = 0, w = screen_w, h = screen_h },
            },
        }
    end

    local title_bar = TitleBar:new{
        width = width,
        with_bottom_line = true,
        title = self.title,
        close_callback = function()
            self:onClose()
        end,
        show_parent = self,
    }

    local buttons = {}
    if self.copy_callback then
        buttons[#buttons + 1] = { text = _("Copy"), callback = self.copy_callback }
    end
    if self.note_callback then
        buttons[#buttons + 1] = { text = _("Save as note"), callback = self.note_callback }
    end
    if self.refresh_callback then
        buttons[#buttons + 1] = {
            text = _("Ask again"),
            callback = function()
                self:onClose()
                self.refresh_callback()
            end,
        }
    end
    buttons[#buttons + 1] = {
        text = _("Close"),
        callback = function()
            self:onClose()
        end,
    }
    local button_table = ButtonTable:new{
        width = width - 2 * Size.padding.default,
        buttons = { buttons },
        zero_sep = true,
        show_parent = self,
    }

    local padding = Size.padding.large
    local html_height = height - title_bar:getHeight()
        - button_table:getSize().h - 2 * padding
    local font_size = G_reader_settings:readSetting("dict_font_size") or 20

    self.html_widget = ScrollHtmlWidget:new{
        html_body = self.html_body,
        css = self.css,
        default_font_size = Screen:scaleBySize(font_size),
        width = width - 2 * padding,
        height = html_height,
        dialog = self,
    }

    self.frame = FrameContainer:new{
        background = Blitbuffer.COLOR_WHITE,
        radius = Size.radius.window,
        padding = 0,
        margin = 0,
        VerticalGroup:new{
            align = "center",
            title_bar,
            FrameContainer:new{
                padding = padding,
                margin = 0,
                bordersize = 0,
                self.html_widget,
            },
            button_table,
        },
    }

    -- ScrollHtmlWidget usa dialog.movable al desplazar el texto.
    self.movable = MovableContainer:new{ self.frame }
    self[1] = CenterContainer:new{
        dimen = Geom:new{ x = 0, y = 0, w = screen_w, h = screen_h },
        self.movable,
    }
end

function DictView:onShow()
    UIManager:setDirty(self, function()
        return "ui", self.frame.dimen
    end)
    return true
end

function DictView:onCloseWidget()
    UIManager:setDirty(nil, function()
        return "partial", self.frame.dimen
    end)
end

function DictView:onClose()
    UIManager:close(self)
    return true
end

-- Un toque fuera de la ventana la cierra.
function DictView:onTapClose(_arg, ges)
    if ges.pos:notIntersectWith(self.frame.dimen) then
        self:onClose()
    end
    return true
end

return DictView
