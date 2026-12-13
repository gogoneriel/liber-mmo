extends Control
## Leiloeiro (Auction House) 3-tab dark-fantasy modal for the Castle Main Square:
##   1. Explorar: browse/filter active listings, place bids, instant buyout
##   2. Vender: list Spare ETH Relics, Potions, ETH Shards, or Safeguards (5% fee)
##   3. Correio / Retirar: 1-click claim for won items, sales proceeds & refunds

const GOLD := MenuTheme.GOLD
const GOLD_BRIGHT := MenuTheme.GOLD_BRIGHT

var _backdrop: ColorRect
var _panel: PanelContainer
var _gold_lbl: Label
var _hint_lbl: Label
var _tab_buttons := {}
var _body: VBoxContainer
var _open := false
var _active_tab := "browse"
var _filter_kind := "all"
var _filter_elem := "all"
var _filter_min_ref := 0

var _sell_start_spin: SpinBox
var _sell_buyout_spin: SpinBox
var _sell_dur_sec := 300


func _ready() -> void:
	add_to_group("auction_ui")
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_modal()
	if Game.has_signal("auction_state_changed") and not Game.auction_state_changed.is_connected(_refresh):
		Game.auction_state_changed.connect(_refresh)
	if Game.has_signal("auction_feedback") and not Game.auction_feedback.is_connected(_on_feedback):
		Game.auction_feedback.connect(_on_feedback)
	if not Game.wallet_changed.is_connected(_refresh):
		Game.wallet_changed.connect(_refresh)


func _exit_tree() -> void:
	if _open:
		Game.ui_modal_open = false


func _build_modal() -> void:
	_backdrop = ColorRect.new()
	_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_backdrop.color = Color(0.02, 0.025, 0.045, 0.66)
	_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_backdrop.visible = false
	add_child(_backdrop)

	_panel = PanelContainer.new()
	_panel.visible = false
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var frame := MenuTheme.panel_box(
		Color(0.055, 0.062, 0.098, 0.97),
		Color(GOLD.r, GOLD.g, GOLD.b, 0.84),
		14, 2, 22, 18
	)
	frame.shadow_color = Color(0.0, 0.0, 0.0, 0.72)
	frame.shadow_size = 24
	frame.shadow_offset = Vector2(0, 8)
	_panel.add_theme_stylebox_override("panel", frame)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)

	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 10)
	var tcol := VBoxContainer.new()
	tcol.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var title := Label.new()
	title.text = "Casa de Leilões · Leiloeiro"
	title.add_theme_font_size_override("font_size", 21)
	title.add_theme_color_override("font_color", GOLD_BRIGHT)
	tcol.add_child(title)
	var sub := Label.new()
	sub.text = "Lances cronometrados · Compra imediata · Taxa de anúncio 5% · Correio de Retirada"
	sub.add_theme_font_size_override("font_size", 12)
	sub.add_theme_color_override("font_color", MenuTheme.TEXT_MUTED)
	tcol.add_child(sub)
	hdr.add_child(tcol)

	_gold_lbl = Label.new()
	_gold_lbl.add_theme_font_size_override("font_size", 15)
	_gold_lbl.add_theme_color_override("font_color", GOLD_BRIGHT)
	hdr.add_child(_gold_lbl)

	var x_btn := Button.new()
	x_btn.text = "✕"
	x_btn.custom_minimum_size = Vector2(34, 34)
	x_btn.focus_mode = Control.FOCUS_NONE
	MenuTheme.apply_button(x_btn, MenuTheme.TEXT_MUTED, 8, 6, 4)
	x_btn.pressed.connect(close_auction)
	hdr.add_child(x_btn)
	root.add_child(hdr)

	var tab_row := HBoxContainer.new()
	tab_row.add_theme_constant_override("separation", 8)
	for spec in [
		{"id": "browse", "label": "Explorar Leilões"},
		{"id": "sell", "label": "Anunciar Item (5%)"},
		{"id": "mail", "label": "Correio / Retirar"},
	]:
		var btn := Button.new()
		btn.text = str(spec["label"])
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0, 36)
		btn.focus_mode = Control.FOCUS_NONE
		btn.pressed.connect(func() -> void:
			_active_tab = str(spec["id"])
			_refresh()
		)
		tab_row.add_child(btn)
		_tab_buttons[str(spec["id"])] = btn
	root.add_child(tab_row)

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 370)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_body = VBoxContainer.new()
	_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body.add_theme_constant_override("separation", 8)
	scroll.add_child(_body)
	root.add_child(scroll)

	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 8)
	_hint_lbl = Label.new()
	_hint_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hint_lbl.add_theme_font_size_override("font_size", 12)
	_hint_lbl.add_theme_color_override("font_color", MenuTheme.TEXT_MUTED)
	foot.add_child(_hint_lbl)
	var refresh_btn := Button.new()
	refresh_btn.text = "Atualizar"
	refresh_btn.custom_minimum_size = Vector2(96, 34)
	refresh_btn.focus_mode = Control.FOCUS_NONE
	MenuTheme.apply_button(refresh_btn, MenuTheme.TEXT_MUTED, 8, 10, 5)
	refresh_btn.pressed.connect(func() -> void: Game.request_auction_refresh())
	foot.add_child(refresh_btn)

	var close_btn := Button.new()
	close_btn.text = Locale.line(Game.lang, "shop_close") + " (Esc)"
	close_btn.custom_minimum_size = Vector2(124, 34)
	close_btn.focus_mode = Control.FOCUS_NONE
	MenuTheme.apply_button(close_btn, GOLD, 8, 12, 5)
	close_btn.pressed.connect(close_auction)
	foot.add_child(close_btn)
	root.add_child(foot)

	_panel.add_child(root)
	add_child(_panel)


func open_auction() -> void:
	if not Game.is_peacetime_castle():
		return
	_open = true
	_backdrop.visible = true
	_panel.visible = true
	Game.ui_modal_open = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_hint_lbl.text = ""
	Game.request_auction_refresh()
	_refresh()
	_layout()


func close_auction() -> void:
	if not _open:
		return
	_open = false
	_backdrop.visible = false
	_panel.visible = false
	Game.ui_modal_open = false


func _unhandled_input(event: InputEvent) -> void:
	if not _open:
		return
	if event is InputEventKey and (event as InputEventKey).pressed and (event as InputEventKey).keycode == KEY_ESCAPE:
		close_auction()
		get_viewport().set_input_as_handled()


func _on_feedback(message: String) -> void:
	if _open and _hint_lbl != null:
		_hint_lbl.text = message
	var hud := get_tree().get_first_node_in_group("hud")
	if hud != null and hud.has_method("hint"):
		hud.hint(message)


func _refresh() -> void:
	if not _open:
		return
	_gold_lbl.text = "%d Ouro" % Game.gold
	var mail_count := Game.c_auction_mail.size()
	var mail_btn: Button = _tab_buttons.get("mail")
	if mail_btn != null:
		mail_btn.text = "Correio / Retirar (%d)" % mail_count if mail_count > 0 else "Correio / Retirar"
	for id in _tab_buttons:
		var btn: Button = _tab_buttons[id]
		var active := str(id) == _active_tab
		MenuTheme.apply_button(btn, GOLD_BRIGHT if active else MenuTheme.TEXT_MUTED, 8, 10, 6)
	for c in _body.get_children():
		c.queue_free()
	match _active_tab:
		"browse":
			_fill_browse()
		"sell":
			_fill_sell()
		"mail":
			_fill_mail()
	_layout()


func _fill_browse() -> void:
	var frow := HBoxContainer.new()
	frow.add_theme_constant_override("separation", 6)
	for kind_spec in [
		["all", "Todos"],
		["relic", "Relíquias ETH"],
		["potion", "Poções"],
		["eth_shards", "Fragmentos"],
		["safeguards", "Selos SLETH"],
	]:
		var fb := Button.new()
		fb.text = str(kind_spec[1])
		fb.custom_minimum_size = Vector2(0, 28)
		fb.focus_mode = Control.FOCUS_NONE
		MenuTheme.apply_button(fb, GOLD if _filter_kind == str(kind_spec[0]) else MenuTheme.TEXT_MUTED, 6, 8, 3)
		fb.pressed.connect(func() -> void:
			_filter_kind = str(kind_spec[0])
			_refresh()
		)
		frow.add_child(fb)
	_body.add_child(frow)

	var shown := 0
	for row_v in Game.c_auction_listings:
		var row: Dictionary = row_v
		var item: Dictionary = row.get("item", {})
		if _filter_kind != "all" and str(item.get("kind", "")) != _filter_kind:
			continue
		shown += 1
		var card := _card()
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 10)
		var info_col := VBoxContainer.new()
		info_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var name_lbl := Label.new()
		name_lbl.text = "#%d  %s" % [int(row["id"]), _describe_item(item)]
		name_lbl.add_theme_font_size_override("font_size", 14)
		name_lbl.add_theme_color_override("font_color", GOLD_BRIGHT)
		info_col.add_child(name_lbl)

		var secs := int(ceil(float(row.get("seconds_left", 0.0))))
		var cur_bid := int(row.get("current_bid", 0))
		var bid_txt := "Sem lances (inicial %d)" % int(row["start_bid"]) if cur_bid <= 0 else "Lance atual: %d (%s)" % [cur_bid, str(row.get("bidder_name", ""))]
		var meta_lbl := Label.new()
		meta_lbl.text = "Vendedor: %s · %s · Restam %02d:%02d" % [str(row.get("seller_name", "?")), bid_txt, secs / 60, secs % 60]
		meta_lbl.add_theme_font_size_override("font_size", 12)
		meta_lbl.add_theme_color_override("font_color", MenuTheme.TEXT_MUTED)
		info_col.add_child(meta_lbl)
		h.add_child(info_col)

		var lid := int(row["id"])
		var is_mine := bool(row.get("is_mine", false))
		var is_highest := bool(row.get("is_highest", false))
		var min_bid := int(row.get("min_next_bid", 1))
		var buyout := int(row.get("buyout", 0))

		if is_mine:
			var cbtn := Button.new()
			cbtn.text = "Cancelar"
			cbtn.custom_minimum_size = Vector2(96, 32)
			cbtn.focus_mode = Control.FOCUS_NONE
			cbtn.disabled = cur_bid > 0
			MenuTheme.apply_button(cbtn, MenuTheme.DANGER, 7, 8, 4)
			cbtn.pressed.connect(func() -> void: Game.send_auction_cancel(lid))
			h.add_child(cbtn)
		else:
			var bid_btn := Button.new()
			bid_btn.text = "Seu Lance" if is_highest else "Lance %d" % min_bid
			bid_btn.custom_minimum_size = Vector2(108, 32)
			bid_btn.focus_mode = Control.FOCUS_NONE
			bid_btn.disabled = is_highest or Game.gold < min_bid
			MenuTheme.apply_button(bid_btn, GOLD, 7, 8, 4)
			bid_btn.pressed.connect(func() -> void: Game.send_auction_bid(lid, min_bid))
			h.add_child(bid_btn)

			if buyout > 0:
				var buy_btn := Button.new()
				buy_btn.text = "Comprar %d" % buyout
				buy_btn.custom_minimum_size = Vector2(118, 32)
				buy_btn.focus_mode = Control.FOCUS_NONE
				buy_btn.disabled = Game.gold < buyout
				MenuTheme.apply_button(buy_btn, Color(0.32, 0.88, 0.48), 7, 8, 4)
				buy_btn.pressed.connect(func() -> void: Game.send_auction_buyout(lid))
				h.add_child(buy_btn)

		card.add_child(h)
		_body.add_child(card)

	if shown == 0:
		var empty := Label.new()
		empty.text = "Nenhum leilão ativo para este filtro."
		empty.add_theme_font_size_override("font_size", 14)
		empty.add_theme_color_override("font_color", MenuTheme.TEXT_MUTED)
		_body.add_child(empty)


func _fill_sell() -> void:
	var cfg := _card()
	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 8)
	var r1 := HBoxContainer.new()
	r1.add_theme_constant_override("separation", 10)
	var l1 := Label.new()
	l1.text = "Lance Inicial:"
	l1.add_theme_font_size_override("font_size", 13)
	r1.add_child(l1)
	_sell_start_spin = SpinBox.new()
	_sell_start_spin.min_value = 1
	_sell_start_spin.max_value = AuctionRules.GOLD_CAP
	_sell_start_spin.value = 50
	_sell_start_spin.custom_minimum_size = Vector2(110, 30)
	r1.add_child(_sell_start_spin)

	var l2 := Label.new()
	l2.text = "Compra Imediata (0 = sem):"
	l2.add_theme_font_size_override("font_size", 13)
	r1.add_child(l2)
	_sell_buyout_spin = SpinBox.new()
	_sell_buyout_spin.min_value = 0
	_sell_buyout_spin.max_value = AuctionRules.GOLD_CAP
	_sell_buyout_spin.value = 100
	_sell_buyout_spin.custom_minimum_size = Vector2(110, 30)
	r1.add_child(_sell_buyout_spin)
	cv.add_child(r1)

	var dur_row := HBoxContainer.new()
	dur_row.add_theme_constant_override("separation", 8)
	var dl := Label.new()
	dl.text = "Duração (taxa 5% antecipada):"
	dl.add_theme_font_size_override("font_size", 13)
	dur_row.add_child(dl)
	for sec in AuctionRules.DURATIONS:
		var db := Button.new()
		db.text = "%d min" % (int(sec) / 60)
		db.custom_minimum_size = Vector2(72, 28)
		db.focus_mode = Control.FOCUS_NONE
		MenuTheme.apply_button(db, GOLD if _sell_dur_sec == int(sec) else MenuTheme.TEXT_MUTED, 6, 8, 3)
		db.pressed.connect(func() -> void:
			_sell_dur_sec = int(sec)
			_refresh()
		)
		dur_row.add_child(db)
	cv.add_child(dur_row)
	cfg.add_child(cv)
	_body.add_child(cfg)

	# Listable items from local wallet
	var any_item := false
	for idx in Game.my_inventory.size():
		any_item = true
		var gitem: Dictionary = Game.my_inventory[idx]
		var glabel := _describe_item({"kind": "gear", "gear": gitem})
		_add_sell_row(glabel, {"kind": "gear", "bag_index": idx})
	for mid in Game.my_materials.keys():
		var mhave := int(Game.my_materials.get(mid, 0))
		if mhave > 0:
			any_item = true
			var mqty := mini(5, mhave)
			_add_sell_row("%s (anunciar x%d de %d)" % [ItemRules.material_name(str(mid)), mqty, mhave], {"kind": "material", "material_id": str(mid), "qty": mqty})
	for idx in Game.eth_spares.size():
		any_item = true
		var rel: Dictionary = Game.eth_spares[idx]
		var label := _describe_item({"kind": "relic", "relic": rel})
		_add_sell_row(label, {"kind": "relic", "spare_index": idx})
	for sku in PotionRules.ORDER:
		var have := int(Game.potions.get(sku, 0))
		if have > 0:
			any_item = true
			var qty := mini(5, have)
			_add_sell_row("%s (anunciar x%d de %d)" % [_describe_item({"kind": "potion", "sku": sku, "qty": qty}), qty, have], {"kind": "potion", "sku": sku, "qty": qty})
	if Game.eth_shards > 0:
		any_item = true
		var qty := mini(5, Game.eth_shards)
		_add_sell_row("Fragmentos ETH (anunciar x%d de %d)" % [qty, Game.eth_shards], {"kind": "eth_shards", "qty": qty})
	if Game.safeguards > 0:
		any_item = true
		_add_sell_row("Selo SLETH (anunciar x1 de %d)" % Game.safeguards, {"kind": "safeguards", "qty": 1})
	if not any_item:
		var none_lbl := Label.new()
		none_lbl.text = "Você não possui Relíquias reservas, Poções, Fragmentos ou Selos para anunciar."
		none_lbl.add_theme_font_size_override("font_size", 13)
		none_lbl.add_theme_color_override("font_color", MenuTheme.TEXT_MUTED)
		_body.add_child(none_lbl)


func _add_sell_row(title_txt: String, spec: Dictionary) -> void:
	var card := _card()
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var lbl := Label.new()
	lbl.text = title_txt
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.add_theme_font_size_override("font_size", 13)
	lbl.add_theme_color_override("font_color", Color.WHITE)
	row.add_child(lbl)

	var btn := Button.new()
	btn.text = "Anunciar"
	btn.custom_minimum_size = Vector2(104, 30)
	btn.focus_mode = Control.FOCUS_NONE
	MenuTheme.apply_button(btn, GOLD, 7, 10, 4)
	btn.pressed.connect(func() -> void:
		var sb := int(_sell_start_spin.value) if _sell_start_spin != null else 50
		var bo := int(_sell_buyout_spin.value) if _sell_buyout_spin != null else 0
		Game.send_auction_list(spec, sb, bo, _sell_dur_sec)
	)
	row.add_child(btn)
	card.add_child(row)
	_body.add_child(card)


func _fill_mail() -> void:
	var mail: Array = Game.c_auction_mail
	if mail.is_empty():
		var empty := Label.new()
		empty.text = "Sua Caixa de Retirada está vazia."
		empty.add_theme_font_size_override("font_size", 14)
		empty.add_theme_color_override("font_color", MenuTheme.TEXT_MUTED)
		_body.add_child(empty)
		return

	var claim_btn := Button.new()
	claim_btn.text = "Retirar Tudo (%d itens/pagamentos)" % mail.size()
	claim_btn.custom_minimum_size = Vector2(0, 40)
	claim_btn.focus_mode = Control.FOCUS_NONE
	MenuTheme.apply_button(claim_btn, Color(0.32, 0.88, 0.48), 8, 12, 6)
	claim_btn.pressed.connect(func() -> void: Game.send_auction_claim())
	_body.add_child(claim_btn)

	for m_v in mail:
		var m: Dictionary = m_v
		var card := _card()
		var lbl := Label.new()
		var parts: Array = []
		if int(m.get("gold", 0)) > 0:
			parts.append("+%d Ouro" % int(m["gold"]))
		var item: Dictionary = m.get("item", {}) if m.get("item", {}) is Dictionary else {}
		if not item.is_empty():
			parts.append(_describe_item(item))
		lbl.text = "%s  —  %s" % [str(m.get("note", "Correio")), " · ".join(parts)]
		lbl.add_theme_font_size_override("font_size", 13)
		lbl.add_theme_color_override("font_color", GOLD_BRIGHT if int(m.get("gold", 0)) > 0 else Color(0.45, 0.94, 1.0))
		card.add_child(lbl)
		_body.add_child(card)


func _describe_item(item: Dictionary) -> String:
	match str(item.get("kind", "")):
		"relic":
			var rel: Dictionary = item.get("relic", {})
			var el := str(rel.get("element", ""))
			return "Relíquia ETH +%d%s" % [int(rel.get("refine", 0)), "" if el.is_empty() else " · " + el.capitalize()]
		"potion":
			var sku := str(item.get("sku", "hp5"))
			var nm := Locale.line(Game.lang, str(PotionRules.sku(sku).get("name_key", sku)))
			return "Poção %s x%d" % [nm, int(item.get("qty", 1))]
		"eth_shards":
			return "Fragmentos ETH x%d" % int(item.get("qty", 1))
		"safeguards":
			return "Selo SLETH x%d" % int(item.get("qty", 1))
		"gear":
			var g: Dictionary = item.get("gear", {})
			return "%s (%s)" % [ItemRules.item_name(g), ItemRules.describe_stats(g)]
		"material":
			return "%s x%d" % [ItemRules.material_name(str(item.get("material_id", ""))), int(item.get("qty", 1))]
		_:
			return "Item"


func _card() -> PanelContainer:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", MenuTheme.flat_box(
		Color(0.082, 0.094, 0.142, 0.96),
		Color(GOLD.r, GOLD.g, GOLD.b, 0.28),
		9, 1, 12, 9
	))
	return card


func _process(_delta: float) -> void:
	if _open and not Game.is_peacetime_castle():
		close_auction()
	if _open:
		_layout()


func _layout() -> void:
	var view := get_viewport().get_visible_rect().size
	if size.x < view.x * 0.9 or size.y < view.y * 0.9:
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		position = Vector2.ZERO
		size = view
	if _panel.visible:
		var pw := minf(880.0, view.x - 40.0)
		var ph := minf(620.0, view.y - 60.0)
		_panel.size = Vector2(pw, ph)
		_panel.position = (view - _panel.size) * 0.5
