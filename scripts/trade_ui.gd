extends Control
## 2-Step Server-Authoritative Player-to-Player Trade UI for the Castle Main Square.
## Supports Ouro, Spare ETH Relics, Potions (6 tiers), ETH Shards, and Safeguards.
## Editing either offer unlocks both Lock & Confirm flags automatically.

const GOLD := MenuTheme.GOLD
const GOLD_BRIGHT := MenuTheme.GOLD_BRIGHT

var _invite_card: PanelContainer
var _invite_lbl: Label
var _invite_from_id := 0

var _backdrop: ColorRect
var _panel: PanelContainer
var _title_lbl: Label
var _sub_lbl: Label
var _my_col: VBoxContainer
var _other_col: VBoxContainer
var _status_lbl: Label
var _lock_btn: Button
var _confirm_btn: Button
var _open := false


func _ready() -> void:
	add_to_group("trade_ui")
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_invite_card()
	_build_modal()
	if Game.has_signal("trade_state_changed") and not Game.trade_state_changed.is_connected(_refresh_state):
		Game.trade_state_changed.connect(_refresh_state)
	if Game.has_signal("trade_invite_received") and not Game.trade_invite_received.is_connected(_on_invite_received):
		Game.trade_invite_received.connect(_on_invite_received)
	if Game.has_signal("trade_feedback") and not Game.trade_feedback.is_connected(_on_feedback):
		Game.trade_feedback.connect(_on_feedback)
	_refresh_state()


func _exit_tree() -> void:
	if _open:
		Game.ui_modal_open = false


func _build_invite_card() -> void:
	_invite_card = PanelContainer.new()
	_invite_card.visible = false
	_invite_card.mouse_filter = Control.MOUSE_FILTER_STOP
	_invite_card.add_theme_stylebox_override("panel", MenuTheme.panel_box(
		Color(0.055, 0.068, 0.105, 0.96),
		Color(GOLD.r, GOLD.g, GOLD.b, 0.88),
		12, 2, 16, 12
	))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	var hdr := Label.new()
	hdr.text = "SOLICITAÇÃO DE TROCA"
	hdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hdr.add_theme_font_size_override("font_size", 13)
	hdr.add_theme_color_override("font_color", GOLD_BRIGHT)
	v.add_child(hdr)
	_invite_lbl = Label.new()
	_invite_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_invite_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_invite_lbl.add_theme_font_size_override("font_size", 14)
	_invite_lbl.add_theme_color_override("font_color", Color.WHITE)
	v.add_child(_invite_lbl)

	var btns := HBoxContainer.new()
	btns.add_theme_constant_override("separation", 10)
	var acc := Button.new()
	acc.text = "Aceitar Troca"
	acc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	acc.custom_minimum_size = Vector2(0, 34)
	acc.focus_mode = Control.FOCUS_NONE
	MenuTheme.apply_button(acc, Color(0.32, 0.88, 0.48), 8, 10, 5)
	acc.pressed.connect(func() -> void:
		var fid := _invite_from_id
		_invite_card.visible = false
		_invite_from_id = 0
		Game.send_trade_response(fid, true)
	)
	btns.add_child(acc)

	var dec := Button.new()
	dec.text = "Recusar"
	dec.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dec.custom_minimum_size = Vector2(0, 34)
	dec.focus_mode = Control.FOCUS_NONE
	MenuTheme.apply_button(dec, MenuTheme.DANGER, 8, 10, 5)
	dec.pressed.connect(func() -> void:
		var fid := _invite_from_id
		_invite_card.visible = false
		_invite_from_id = 0
		Game.send_trade_response(fid, false)
	)
	btns.add_child(dec)
	v.add_child(btns)
	_invite_card.add_child(v)
	add_child(_invite_card)


func _build_modal() -> void:
	_backdrop = ColorRect.new()
	_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_backdrop.color = Color(0.02, 0.025, 0.045, 0.65)
	_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_backdrop.visible = false
	add_child(_backdrop)

	_panel = PanelContainer.new()
	_panel.visible = false
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var frame := MenuTheme.panel_box(
		Color(0.055, 0.062, 0.098, 0.97),
		Color(GOLD.r, GOLD.g, GOLD.b, 0.82),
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
	_title_lbl = Label.new()
	_title_lbl.text = "Troca Segura (2 Etapas)"
	_title_lbl.add_theme_font_size_override("font_size", 20)
	_title_lbl.add_theme_color_override("font_color", GOLD_BRIGHT)
	tcol.add_child(_title_lbl)
	_sub_lbl = Label.new()
	_sub_lbl.add_theme_font_size_override("font_size", 12)
	_sub_lbl.add_theme_color_override("font_color", MenuTheme.TEXT_MUTED)
	tcol.add_child(_sub_lbl)
	hdr.add_child(tcol)

	var cancel_x := Button.new()
	cancel_x.text = "✕"
	cancel_x.custom_minimum_size = Vector2(34, 34)
	cancel_x.focus_mode = Control.FOCUS_NONE
	MenuTheme.apply_button(cancel_x, MenuTheme.DANGER, 8, 6, 4)
	cancel_x.pressed.connect(func() -> void: Game.send_trade_cancel())
	hdr.add_child(cancel_x)
	root.add_child(hdr)

	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 14)
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL

	var my_scroll := ScrollContainer.new()
	my_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	my_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	my_scroll.custom_minimum_size = Vector2(0, 340)
	my_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_my_col = VBoxContainer.new()
	_my_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_my_col.add_theme_constant_override("separation", 8)
	my_scroll.add_child(_my_col)
	cols.add_child(my_scroll)

	var vsep := ColorRect.new()
	vsep.custom_minimum_size = Vector2(1, 0)
	vsep.color = Color(GOLD.r, GOLD.g, GOLD.b, 0.25)
	cols.add_child(vsep)

	var other_scroll := ScrollContainer.new()
	other_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	other_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	other_scroll.custom_minimum_size = Vector2(0, 340)
	other_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_other_col = VBoxContainer.new()
	_other_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_other_col.add_theme_constant_override("separation", 8)
	other_scroll.add_child(_other_col)
	cols.add_child(other_scroll)
	root.add_child(cols)

	_status_lbl = Label.new()
	_status_lbl.add_theme_font_size_override("font_size", 13)
	_status_lbl.add_theme_color_override("font_color", GOLD_BRIGHT)
	root.add_child(_status_lbl)

	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 10)
	_lock_btn = Button.new()
	_lock_btn.text = "1. Travar Oferta"
	_lock_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_lock_btn.custom_minimum_size = Vector2(0, 38)
	_lock_btn.focus_mode = Control.FOCUS_NONE
	MenuTheme.apply_button(_lock_btn, GOLD, 8, 10, 6)
	_lock_btn.pressed.connect(func() -> void:
		var locked := bool(Game.c_my_trade.get("my_locked", false))
		Game.send_trade_lock(not locked)
	)
	foot.add_child(_lock_btn)

	_confirm_btn = Button.new()
	_confirm_btn.text = "2. Confirmar Troca"
	_confirm_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_confirm_btn.custom_minimum_size = Vector2(0, 38)
	_confirm_btn.focus_mode = Control.FOCUS_NONE
	MenuTheme.apply_button(_confirm_btn, Color(0.32, 0.88, 0.48), 8, 10, 6)
	_confirm_btn.pressed.connect(func() -> void: Game.send_trade_confirm())
	foot.add_child(_confirm_btn)

	var cancel_btn := Button.new()
	cancel_btn.text = "Cancelar"
	cancel_btn.custom_minimum_size = Vector2(110, 38)
	cancel_btn.focus_mode = Control.FOCUS_NONE
	MenuTheme.apply_button(cancel_btn, MenuTheme.DANGER, 8, 10, 6)
	cancel_btn.pressed.connect(func() -> void: Game.send_trade_cancel())
	foot.add_child(cancel_btn)
	root.add_child(foot)

	_panel.add_child(root)
	add_child(_panel)


func close_trade() -> void:
	if _open:
		Game.send_trade_cancel()


func _on_invite_received(from_id: int, from_name: String) -> void:
	_invite_from_id = from_id
	_invite_lbl.text = "%s quer iniciar uma troca com você." % from_name
	_invite_card.visible = true
	_layout()


func _on_feedback(message: String) -> void:
	if _open and _status_lbl != null:
		_status_lbl.text = message
	var hud := get_tree().get_first_node_in_group("hud")
	if hud != null and hud.has_method("hint"):
		hud.hint(message)


func _refresh_state() -> void:
	var tr: Dictionary = Game.c_my_trade
	var should_open := not tr.is_empty() and Game.is_peacetime_castle()
	if not should_open:
		if _open:
			_open = false
			_backdrop.visible = false
			_panel.visible = false
			Game.ui_modal_open = false
		return
	if not _open:
		_open = true
		_invite_card.visible = false
		_backdrop.visible = true
		_panel.visible = true
		Game.ui_modal_open = true
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_rebuild_columns(tr)
	_layout()


func _rebuild_columns(tr: Dictionary) -> void:
	for c in _my_col.get_children():
		c.queue_free()
	for c in _other_col.get_children():
		c.queue_free()

	var partner_name := str(tr.get("partner_name", "Parceiro"))
	var my_offer: Dictionary = tr.get("my_offer", TradeRules.empty_offer())
	var other_offer: Dictionary = tr.get("other_offer", TradeRules.empty_offer())
	var my_locked := bool(tr.get("my_locked", false))
	var other_locked := bool(tr.get("other_locked", false))
	var my_confirmed := bool(tr.get("my_confirmed", false))
	var other_confirmed := bool(tr.get("other_confirmed", false))

	_sub_lbl.text = "Negociando com %s · Qualquer edição destrava ambas as ofertas" % partner_name

	# Left column: my editable offer
	var my_hdr := Label.new()
	my_hdr.text = "SUA OFERTA (%s)" % ("TRAVADA" if my_locked else "EDITANDO")
	my_hdr.add_theme_font_size_override("font_size", 14)
	my_hdr.add_theme_color_override("font_color", Color(0.45, 0.95, 0.6) if my_locked else GOLD_BRIGHT)
	_my_col.add_child(my_hdr)

	_add_qty_row(_my_col, "Ouro (saldo %d)" % Game.gold, int(my_offer.get("gold", 0)), Game.gold, func(val: int) -> void:
		var next := _copy_offer(my_offer)
		next["gold"] = val
		Game.send_trade_offer(next)
	)
	_add_qty_row(_my_col, "Fragmentos ETH (saldo %d)" % Game.eth_shards, int(my_offer.get("eth_shards", 0)), Game.eth_shards, func(val: int) -> void:
		var next := _copy_offer(my_offer)
		next["eth_shards"] = val
		Game.send_trade_offer(next)
	)
	_add_qty_row(_my_col, "Selos SLETH (saldo %d)" % Game.safeguards, int(my_offer.get("safeguards", 0)), Game.safeguards, func(val: int) -> void:
		var next := _copy_offer(my_offer)
		next["safeguards"] = val
		Game.send_trade_offer(next)
	)

	var my_pots: Dictionary = my_offer.get("potions", {})
	for sku in PotionRules.ORDER:
		var have := int(Game.potions.get(sku, 0))
		if have <= 0 and int(my_pots.get(sku, 0)) <= 0:
			continue
		var row_name := Locale.line(Game.lang, str(PotionRules.sku(sku).get("name_key", sku)))
		_add_qty_row(_my_col, "%s (x%d)" % [row_name, have], int(my_pots.get(sku, 0)), have, func(val: int) -> void:
			var next := _copy_offer(my_offer)
			var p: Dictionary = (next["potions"] as Dictionary).duplicate(true)
			if val > 0:
				p[sku] = val
			else:
				p.erase(sku)
			next["potions"] = p
			Game.send_trade_offer(next)
		)

	var chosen_idxs: Array = my_offer.get("spare_indices", [])
	if not Game.eth_spares.is_empty():
		var rh := Label.new()
		rh.text = "Relíquias ETH Reservas (clique para incluir/remover):"
		rh.add_theme_font_size_override("font_size", 12)
		rh.add_theme_color_override("font_color", MenuTheme.TEXT_MUTED)
		_my_col.add_child(rh)
		for idx in Game.eth_spares.size():
			var r: Dictionary = Game.eth_spares[idx]
			var picked := chosen_idxs.has(idx)
			var btn := Button.new()
			btn.text = "%sRelíquia ETH +%d%s" % [
				"✓ " if picked else "+ ",
				int(r.get("refine", 0)),
				"" if str(r.get("element", "")).is_empty() else " · " + str(r.get("element", "")).capitalize(),
			]
			btn.custom_minimum_size = Vector2(0, 30)
			btn.focus_mode = Control.FOCUS_NONE
			MenuTheme.apply_button(btn, Color(0.42, 0.94, 1.0) if picked else MenuTheme.TEXT_MUTED, 6, 8, 4)
			btn.pressed.connect(func() -> void:
				var next := _copy_offer(my_offer)
				var arr: Array = (next["spare_indices"] as Array).duplicate()
				if arr.has(idx):
					arr.erase(idx)
				else:
					arr.append(idx)
				next["spare_indices"] = arr
				Game.send_trade_offer(next)
			)
			_my_col.add_child(btn)

	var chosen_gear: Array = my_offer.get("gear_indices", [])
	if not Game.my_inventory.is_empty():
		var gh := Label.new()
		gh.text = "Equipamentos na Bolsa (clique para incluir/remover):"
		gh.add_theme_font_size_override("font_size", 12)
		gh.add_theme_color_override("font_color", MenuTheme.TEXT_MUTED)
		_my_col.add_child(gh)
		for gidx in Game.my_inventory.size():
			var gitem: Dictionary = Game.my_inventory[gidx]
			var gpicked := chosen_gear.has(gidx)
			var gbtn := Button.new()
			gbtn.text = "%s%s" % ["✓ " if gpicked else "+ ", ItemRules.item_name(gitem)]
			gbtn.custom_minimum_size = Vector2(0, 30)
			gbtn.focus_mode = Control.FOCUS_NONE
			MenuTheme.apply_button(gbtn, ItemRules.rarity_color(str(gitem.get("rarity", "common"))) if gpicked else MenuTheme.TEXT_MUTED, 6, 8, 4)
			gbtn.pressed.connect(func() -> void:
				var next := _copy_offer(my_offer)
				var arr: Array = (next["gear_indices"] as Array).duplicate()
				if arr.has(gidx):
					arr.erase(gidx)
				else:
					arr.append(gidx)
				next["gear_indices"] = arr
				Game.send_trade_offer(next)
			)
			_my_col.add_child(gbtn)

	# Right column: partner read-only offer
	var ohdr := Label.new()
	ohdr.text = "OFERTA DE %s (%s)" % [partner_name.to_upper(), "TRAVADA" if other_locked else "EDITANDO"]
	ohdr.add_theme_font_size_override("font_size", 14)
	ohdr.add_theme_color_override("font_color", Color(0.45, 0.95, 0.6) if other_locked else GOLD_BRIGHT)
	_other_col.add_child(ohdr)

	_add_summary_line(_other_col, "Ouro: %d" % int(other_offer.get("gold", 0)), GOLD_BRIGHT)
	if int(other_offer.get("eth_shards", 0)) > 0:
		_add_summary_line(_other_col, "Fragmentos ETH: %d" % int(other_offer.get("eth_shards", 0)), Color(0.45, 0.94, 1.0))
	if int(other_offer.get("safeguards", 0)) > 0:
		_add_summary_line(_other_col, "Selos SLETH: %d" % int(other_offer.get("safeguards", 0)), Color(0.86, 0.72, 1.0))
	var opots: Dictionary = other_offer.get("potions", {})
	for sku in PotionRules.ORDER:
		var q := int(opots.get(sku, 0))
		if q > 0:
			var nm := Locale.line(Game.lang, str(PotionRules.sku(sku).get("name_key", sku)))
			_add_summary_line(_other_col, "Poção %s x%d" % [nm, q], Color.WHITE)
	var orelics: Array = other_offer.get("relics", [])
	for entry_v in orelics:
		var entry: Dictionary = entry_v
		var rel: Dictionary = entry.get("relic", {})
		var el := str(rel.get("element", ""))
		_add_summary_line(_other_col, "Relíquia ETH +%d%s" % [int(rel.get("refine", 0)), "" if el.is_empty() else " · " + el.capitalize()], Color(0.45, 0.94, 1.0))
	var ogear: Array = other_offer.get("gear", [])
	for entry_v in ogear:
		var entry: Dictionary = entry_v
		var gitem: Dictionary = entry.get("item", {})
		_add_summary_line(_other_col, ItemRules.item_name(gitem), ItemRules.rarity_color(str(gitem.get("rarity", "common"))))
	var omats: Dictionary = other_offer.get("materials", {})
	for mid in omats.keys():
		var mq := int(omats.get(mid, 0))
		if mq > 0:
			_add_summary_line(_other_col, "%s x%d" % [ItemRules.material_name(str(mid)), mq], Color(0.55, 0.92, 0.72))

	_lock_btn.text = "Destravar Oferta" if my_locked else "1. Travar Oferta"
	var both_locked := my_locked and other_locked
	_confirm_btn.disabled = (not both_locked) or my_confirmed
	_confirm_btn.text = "Aguardando %s..." % partner_name if my_confirmed else "2. Confirmar Troca"
	if both_locked:
		_status_lbl.text = "Ambas as ofertas travadas! Confirme para concluir a troca atômica.%s" % (
			" (%s já confirmou)" % partner_name if other_confirmed else ""
		)
	else:
		_status_lbl.text = "Ajuste sua oferta e clique em Travar Oferta."


func _add_qty_row(parent: VBoxContainer, label_txt: String, current: int, max_val: int, on_change: Callable) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var lbl := Label.new()
	lbl.text = label_txt
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.add_theme_font_size_override("font_size", 13)
	lbl.add_theme_color_override("font_color", Color.WHITE)
	row.add_child(lbl)

	var minus := Button.new()
	minus.text = "-"
	minus.custom_minimum_size = Vector2(28, 26)
	minus.focus_mode = Control.FOCUS_NONE
	minus.disabled = current <= 0
	MenuTheme.apply_button(minus, MenuTheme.TEXT_MUTED, 5, 4, 2)
	minus.pressed.connect(func() -> void: on_change.call(maxi(0, current - (10 if max_val >= 100 else 1))))
	row.add_child(minus)

	var val_lbl := Label.new()
	val_lbl.text = str(current)
	val_lbl.custom_minimum_size = Vector2(54, 0)
	val_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	val_lbl.add_theme_font_size_override("font_size", 13)
	val_lbl.add_theme_color_override("font_color", GOLD_BRIGHT)
	row.add_child(val_lbl)

	var plus := Button.new()
	plus.text = "+"
	plus.custom_minimum_size = Vector2(28, 26)
	plus.focus_mode = Control.FOCUS_NONE
	plus.disabled = current >= max_val
	MenuTheme.apply_button(plus, GOLD, 5, 4, 2)
	plus.pressed.connect(func() -> void: on_change.call(mini(max_val, current + (10 if max_val >= 100 else 1))))
	row.add_child(plus)

	parent.add_child(row)


func _add_summary_line(parent: VBoxContainer, txt: String, color: Color) -> void:
	var lbl := Label.new()
	lbl.text = "• " + txt
	lbl.add_theme_font_size_override("font_size", 13)
	lbl.add_theme_color_override("font_color", color)
	parent.add_child(lbl)


func _copy_offer(offer: Dictionary) -> Dictionary:
	return {
		"gold": int(offer.get("gold", 0)),
		"eth_shards": int(offer.get("eth_shards", 0)),
		"safeguards": int(offer.get("safeguards", 0)),
		"potions": (offer.get("potions", {}) as Dictionary).duplicate(true),
		"spare_indices": (offer.get("spare_indices", []) as Array).duplicate(),
		"gear_indices": (offer.get("gear_indices", []) as Array).duplicate(),
		"materials": (offer.get("materials", {}) as Dictionary).duplicate(true),
	}


func _process(_delta: float) -> void:
	if not Game.is_peacetime_castle():
		_invite_card.visible = false
	_layout()


func _layout() -> void:
	var view := get_viewport().get_visible_rect().size
	if size.x < view.x * 0.9 or size.y < view.y * 0.9:
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		position = Vector2.ZERO
		size = view
	if _invite_card.visible:
		var isz := _invite_card.get_combined_minimum_size()
		_invite_card.size = Vector2(maxf(320.0, isz.x), isz.y)
		_invite_card.position = Vector2((view.x - _invite_card.size.x) * 0.5, 198.0)
	if _panel.visible:
		var pw := minf(840.0, view.x - 40.0)
		var ph := minf(580.0, view.y - 60.0)
		_panel.size = Vector2(pw, ph)
		_panel.position = (view - _panel.size) * 0.5
