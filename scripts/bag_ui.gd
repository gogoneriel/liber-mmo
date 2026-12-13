class_name BagUI
extends Control
## Interactive Bolsa (Bag) modal with category tabs (All, Potions, ETH Relics,
## Materials), Ouro & capacity counters, belt slot assignment (8/9/0/7), potion
## drinking, and ETH Relic equip/swap/discard actions.

signal closed

const BELT_KEYS := ["8", "9", "0", "7"]

var _open := false
var _active_tab := "all"
var _discard_armed := -1

var _title_lbl: Label
var _stats_lbl: Label
var _tab_buttons := {}
var _list_box: VBoxContainer


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_build_ui()
	if not Game.wallet_changed.is_connected(refresh):
		Game.wallet_changed.connect(refresh)
	refresh()


func _exit_tree() -> void:
	if Game.wallet_changed.is_connected(refresh):
		Game.wallet_changed.disconnect(refresh)


func is_open() -> bool:
	return _open


func open_panel() -> void:
	_open = true
	_discard_armed = -1
	visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	refresh()


func close_panel() -> void:
	if not _open:
		return
	_open = false
	_discard_armed = -1
	visible = false
	closed.emit()


func _build_ui() -> void:
	var backdrop := ColorRect.new()
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.02, 0.025, 0.045, 0.68)
	add_child(backdrop)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(640, 500)
	panel.add_theme_stylebox_override("panel", MenuTheme.panel_box(MenuTheme.PANEL_BG, MenuTheme.GOLD, 14, 2, 20, 16))
	center.add_child(panel)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	panel.add_child(col)

	var hdr := HBoxContainer.new()
	hdr.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_child(hdr)

	_title_lbl = MenuTheme.make_label("Bolsa", 20, MenuTheme.GOLD_BRIGHT)
	_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(_title_lbl)

	var close_btn := Button.new()
	close_btn.text = "✕"
	close_btn.custom_minimum_size = Vector2(34, 32)
	close_btn.focus_mode = Control.FOCUS_NONE
	MenuTheme.apply_button(close_btn)
	close_btn.pressed.connect(close_panel)
	hdr.add_child(close_btn)

	_stats_lbl = MenuTheme.make_label("", 13, MenuTheme.GOLD)
	col.add_child(_stats_lbl)

	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 6)
	col.add_child(tabs)
	for tab_id in ["all", "gear", "potions", "relics", "materials"]:
		var tb := Button.new()
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tb.custom_minimum_size = Vector2(0, 32)
		tb.add_theme_font_size_override("font_size", 12)
		tb.focus_mode = Control.FOCUS_NONE
		tb.pressed.connect(_select_tab.bind(tab_id))
		tabs.add_child(tb)
		_tab_buttons[tab_id] = tb

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(scroll)

	_list_box = VBoxContainer.new()
	_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_box.add_theme_constant_override("separation", 8)
	scroll.add_child(_list_box)


func _select_tab(tab_id: String) -> void:
	AudioDirector.play_ui("ui_click")
	_active_tab = tab_id
	_discard_armed = -1
	refresh()


func refresh() -> void:
	if _list_box == null:
		return
	var lang := Game.lang
	_title_lbl.text = "%s  [B]" % Locale.line(lang, "bag_title")
	_stats_lbl.text = "%s: %d/%d   ·   ETH Shards: %d   ·   SLETH: %d   ·   Bag: %d/%d   ·   %s" % [
		Locale.line(lang, "gold_name"),
		Game.gold,
		Game.GOLD_CAP,
		Game.eth_shards,
		Game.safeguards,
		Game.my_inventory.size(),
		ItemRules.MAX_BAG_ITEMS,
		Locale.line(lang, "bag_capacity") % [Game.eth_spares.size(), EthRelicRules.MAX_SPARES],
	]
	var tab_keys := {
		"all": "bag_tab_all",
		"gear": "Equipamentos",
		"potions": "bag_tab_potions",
		"relics": "bag_tab_relics",
		"materials": "bag_tab_materials",
	}
	for tid in _tab_buttons.keys():
		var btn := _tab_buttons[tid] as Button
		btn.text = "Equipamentos" if str(tid) == "gear" else Locale.line(lang, str(tab_keys[tid]))
		MenuTheme.apply_pill(btn, str(tid) == _active_tab, MenuTheme.GOLD)

	for child in _list_box.get_children():
		child.queue_free()

	var count_rows := 0
	if _active_tab == "all" or _active_tab == "gear":
		count_rows += _populate_gear()
	if _active_tab == "all" or _active_tab == "potions":
		count_rows += _populate_potions()
	if _active_tab == "all" or _active_tab == "relics":
		count_rows += _populate_relics()
	if _active_tab == "all" or _active_tab == "materials":
		count_rows += _populate_materials()

	if count_rows == 0:
		var empty := MenuTheme.make_label(Locale.line(lang, "bag_empty"), 13, MenuTheme.TEXT_MUTED, HORIZONTAL_ALIGNMENT_CENTER)
		_list_box.add_child(empty)


func _populate_potions() -> int:
	var lang := Game.lang
	var added := 0
	for sku in PotionRules.ORDER:
		var qty := int(Game.potions.get(sku, 0))
		if qty <= 0:
			continue
		added += 1
		var row_data := PotionRules.sku(sku)
		var is_hp := str(row_data.get("kind", "hp")) == "hp"
		var card := _item_card(Color(0.88, 0.28, 0.30, 0.55) if is_hp else Color(0.28, 0.58, 0.96, 0.55))
		var hbox := HBoxContainer.new()
		hbox.add_theme_constant_override("separation", 8)
		hbox.alignment = BoxContainer.ALIGNMENT_CENTER
		card.add_child(hbox)

		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var name_lbl := MenuTheme.make_label("%s  x%d" % [Locale.line(lang, str(row_data["name_key"])), qty], 13, MenuTheme.TEXT_PRIMARY)
		var eff_fmt := Locale.line(lang, "effect_hp" if is_hp else "effect_mp")
		var desc_lbl := MenuTheme.make_label(eff_fmt % int(row_data["pct"]), 11, MenuTheme.TEXT_MUTED)
		info.add_child(name_lbl)
		info.add_child(desc_lbl)
		hbox.add_child(info)

		var use_btn := Button.new()
		use_btn.text = Locale.line(lang, "bag_use")
		use_btn.custom_minimum_size = Vector2(64, 30)
		use_btn.focus_mode = Control.FOCUS_NONE
		MenuTheme.apply_cta(use_btn, MenuTheme.GOLD)
		use_btn.pressed.connect(_use_potion.bind(sku))
		hbox.add_child(use_btn)

		for s_idx in PotionRules.SHORTCUTS:
			var sbtn := Button.new()
			var assigned: bool = str(Game.potion_slots[s_idx]) == str(sku)
			sbtn.text = BELT_KEYS[s_idx]
			sbtn.tooltip_text = Locale.line(lang, "bag_slot_btn") % BELT_KEYS[s_idx]
			sbtn.custom_minimum_size = Vector2(30, 30)
			sbtn.focus_mode = Control.FOCUS_NONE
			MenuTheme.apply_pill(sbtn, assigned, MenuTheme.GOLD)
			sbtn.pressed.connect(_assign_potion.bind(s_idx, sku))
			hbox.add_child(sbtn)
		_list_box.add_child(card)
	return added


func _populate_relics() -> int:
	var lang := Game.lang
	var added := 0
	if EthRelicRules.has_relic(Game.eth_equipped):
		added += 1
		var eq: Dictionary = Game.eth_equipped
		var card := _item_card(MenuTheme.GOLD)
		var hbox := HBoxContainer.new()
		hbox.add_theme_constant_override("separation", 10)
		hbox.alignment = BoxContainer.ALIGNMENT_CENTER
		card.add_child(hbox)
		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var lvl := EthRelicRules.refine_level(eq)
		var elem := str(eq.get("element", ""))
		var title := "ETH Relic +%d%s  [%s]" % [lvl, (" · " + elem.to_upper()) if not elem.is_empty() else "", Locale.line(lang, "bag_equipped")]
		info.add_child(MenuTheme.make_label(title, 13, MenuTheme.GOLD_BRIGHT))
		info.add_child(MenuTheme.make_label("+%d%% HP/MP/ATK%s" % [int(round(lvl * EthRelicRules.DMG_PER_REFINE * 100.0)), "  ·  NFT" if EthRelicRules.is_nft(eq) else ""], 11, MenuTheme.TEXT_MUTED))
		hbox.add_child(info)
		var uneq := Button.new()
		uneq.text = "↓"
		uneq.custom_minimum_size = Vector2(36, 30)
		uneq.focus_mode = Control.FOCUS_NONE
		MenuTheme.apply_button(uneq)
		uneq.pressed.connect(func() -> void:
			AudioDirector.play_ui("ui_click")
			Game.equip_eth_relic(-1)
		)
		hbox.add_child(uneq)
		_list_box.add_child(card)

	for i in Game.eth_spares.size():
		added += 1
		var sp: Dictionary = Game.eth_spares[i]
		var lvl := EthRelicRules.refine_level(sp)
		var elem := str(sp.get("element", ""))
		var card := _item_card(MenuTheme.BORDER_SUBTLE)
		var hbox := HBoxContainer.new()
		hbox.add_theme_constant_override("separation", 8)
		hbox.alignment = BoxContainer.ALIGNMENT_CENTER
		card.add_child(hbox)
		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var title := "ETH Relic +%d%s" % [lvl, (" · " + elem.to_upper()) if not elem.is_empty() else ""]
		info.add_child(MenuTheme.make_label(title, 13, MenuTheme.TEXT_PRIMARY))
		info.add_child(MenuTheme.make_label("+%d%% HP/MP/ATK%s" % [int(round(lvl * EthRelicRules.DMG_PER_REFINE * 100.0)), "  ·  NFT" if EthRelicRules.is_nft(sp) else ""], 11, MenuTheme.TEXT_MUTED))
		hbox.add_child(info)

		var eq_btn := Button.new()
		eq_btn.text = Locale.line(lang, "bag_equip")
		eq_btn.custom_minimum_size = Vector2(84, 30)
		eq_btn.focus_mode = Control.FOCUS_NONE
		MenuTheme.apply_cta(eq_btn, MenuTheme.GOLD)
		eq_btn.pressed.connect(func() -> void:
			AudioDirector.play_ui("ui_confirm")
			Game.equip_eth_relic(i)
		)
		hbox.add_child(eq_btn)

		var disc_btn := Button.new()
		disc_btn.text = Locale.line(lang, "esc_confirm_yes") if _discard_armed == i else Locale.line(lang, "bag_discard")
		disc_btn.custom_minimum_size = Vector2(88, 30)
		disc_btn.focus_mode = Control.FOCUS_NONE
		MenuTheme.apply_button(disc_btn, MenuTheme.DANGER if _discard_armed == i else MenuTheme.TEXT_MUTED, 7, 8, 4)
		disc_btn.pressed.connect(_on_discard_pressed.bind(i))
		hbox.add_child(disc_btn)
		_list_box.add_child(card)
	return added


func _populate_gear() -> int:
	var added := 0
	for slot in ItemRules.EQUIP_SLOTS:
		var eq_item: Dictionary = Game.my_equipment.get(slot, {})
		if eq_item.is_empty():
			continue
		added += 1
		var rcol := ItemRules.rarity_color(str(eq_item.get("rarity", "common")))
		var card := _item_card(rcol)
		var hbox := HBoxContainer.new()
		hbox.add_theme_constant_override("separation", 8)
		hbox.alignment = BoxContainer.ALIGNMENT_CENTER
		card.add_child(hbox)
		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.add_child(MenuTheme.make_label("[%s] %s  (Equipado)" % [str(slot).to_upper(), ItemRules.item_name(eq_item)], 13, rcol))
		info.add_child(MenuTheme.make_label(ItemRules.describe_stats(eq_item), 11, MenuTheme.TEXT_MUTED))
		hbox.add_child(info)
		var uneq := Button.new()
		uneq.text = "Desequipar"
		uneq.custom_minimum_size = Vector2(92, 30)
		uneq.focus_mode = Control.FOCUS_NONE
		MenuTheme.apply_button(uneq)
		uneq.pressed.connect(func() -> void:
			AudioDirector.play_ui("ui_click")
			Game.unequip_gear(str(slot))
		)
		hbox.add_child(uneq)
		_list_box.add_child(card)

	for i in Game.my_inventory.size():
		var item: Dictionary = Game.my_inventory[i]
		if item.is_empty():
			continue
		added += 1
		var rcol := ItemRules.rarity_color(str(item.get("rarity", "common")))
		var spec := ItemRules.item_spec(item)
		var req_lv := int(spec.get("req_level", 1))
		var card := _item_card(rcol)
		var hbox := HBoxContainer.new()
		hbox.add_theme_constant_override("separation", 8)
		hbox.alignment = BoxContainer.ALIGNMENT_CENTER
		card.add_child(hbox)
		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.add_child(MenuTheme.make_label("[%s] %s  (Nv.%d)" % [str(item.get("slot", "")).to_upper(), ItemRules.item_name(item), req_lv], 13, rcol))
		info.add_child(MenuTheme.make_label("%s  ·  Venda: %d Ouro" % [ItemRules.describe_stats(item), ItemRules.sell_price(item)], 11, MenuTheme.TEXT_MUTED))
		hbox.add_child(info)
		var can_eq := ItemRules.can_equip(item, Game.my_class, Game.my_level)
		var eq_btn := Button.new()
		eq_btn.text = "Equipar"
		eq_btn.disabled = not bool(can_eq["ok"])
		eq_btn.custom_minimum_size = Vector2(80, 30)
		eq_btn.focus_mode = Control.FOCUS_NONE
		MenuTheme.apply_cta(eq_btn, MenuTheme.GOLD)
		eq_btn.pressed.connect(func() -> void:
			AudioDirector.play_ui("ui_confirm")
			Game.equip_gear(i)
		)
		hbox.add_child(eq_btn)
		var sell_btn := Button.new()
		sell_btn.text = "Vender (%dg)" % ItemRules.sell_price(item)
		sell_btn.custom_minimum_size = Vector2(96, 30)
		sell_btn.focus_mode = Control.FOCUS_NONE
		MenuTheme.apply_button(sell_btn)
		sell_btn.pressed.connect(func() -> void:
			AudioDirector.play_ui("ui_click")
			Game.sell_gear(i)
		)
		hbox.add_child(sell_btn)
		_list_box.add_child(card)
	return added


func _populate_materials() -> int:
	var lang := Game.lang
	var added := 0
	var shard_card := _item_card(Color(0.34, 0.86, 0.96, 0.55))
	var sbox := VBoxContainer.new()
	sbox.add_child(MenuTheme.make_label("ETH Shards  x%d / %d" % [Game.eth_shards, EthRelicRules.SHARDS_CAP], 13, Color(0.68, 0.94, 1.0)))
	sbox.add_child(MenuTheme.make_label(Locale.line(lang, "bag_shards_hint"), 11, MenuTheme.TEXT_MUTED))
	shard_card.add_child(sbox)
	_list_box.add_child(shard_card)
	added += 1

	var safe_card := _item_card(Color(0.95, 0.78, 0.30, 0.55))
	var fbox := VBoxContainer.new()
	fbox.add_child(MenuTheme.make_label("SLETH  x%d / %d" % [Game.safeguards, EthRelicRules.SAFEGUARD_CAP], 13, MenuTheme.GOLD_BRIGHT))
	fbox.add_child(MenuTheme.make_label(Locale.line(lang, "bag_safeguards_hint"), 11, MenuTheme.TEXT_MUTED))
	safe_card.add_child(fbox)
	_list_box.add_child(safe_card)
	added += 1

	for mid in ItemRules.MATERIAL_CATALOG.keys():
		var qty := int(Game.my_materials.get(mid, 0))
		if qty <= 0:
			continue
		added += 1
		var unit := ItemRules.material_sell_price(str(mid))
		var mcard := _item_card(Color(0.42, 0.78, 0.62, 0.55))
		var hbox := HBoxContainer.new()
		hbox.add_theme_constant_override("separation", 8)
		hbox.alignment = BoxContainer.ALIGNMENT_CENTER
		mcard.add_child(hbox)
		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.add_child(MenuTheme.make_label("%s  x%d" % [ItemRules.material_name(str(mid)), qty], 13, MenuTheme.TEXT_PRIMARY))
		info.add_child(MenuTheme.make_label("Material de missao / venda (%d Ouro cada)" % unit, 11, MenuTheme.TEXT_MUTED))
		hbox.add_child(info)
		var sbtn := Button.new()
		sbtn.text = "Vender x1 (%dg)" % unit
		sbtn.custom_minimum_size = Vector2(110, 30)
		sbtn.focus_mode = Control.FOCUS_NONE
		MenuTheme.apply_button(sbtn)
		sbtn.pressed.connect(func() -> void:
			AudioDirector.play_ui("ui_click")
			Game.sell_material(str(mid), 1)
		)
		hbox.add_child(sbtn)
		_list_box.add_child(mcard)
	return added


func _item_card(border: Color) -> PanelContainer:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", MenuTheme.flat_box(MenuTheme.PANEL_INNER, border, 10, 1, 12, 8))
	return card


func _assign_potion(slot_idx: int, sku: String) -> void:
	AudioDirector.play_ui("ui_click")
	Game.assign_potion(slot_idx, sku)
	refresh()


func _use_potion(sku: String) -> void:
	AudioDirector.play_ui("ui_click")
	var slot_idx := Game.potion_slots.find(sku)
	if slot_idx < 0:
		slot_idx = PotionRules.auto_slot(Game.potion_slots, sku)
		if slot_idx < 0:
			slot_idx = 0
		Game.assign_potion(slot_idx, sku)
	var pawn := _local_pawn()
	if pawn != null and pawn.has_method("request_potion"):
		pawn.request_potion(slot_idx)
	refresh()


func _on_discard_pressed(idx: int) -> void:
	AudioDirector.play_ui("ui_click")
	if _discard_armed != idx:
		_discard_armed = idx
		refresh()
		return
	_discard_armed = -1
	Game.discard_eth_relic(idx)
	refresh()


func _local_pawn() -> Node:
	for node in get_tree().get_nodes_in_group("players"):
		if is_instance_valid(node) and node.get("arm") != null:
			return node
	return null
