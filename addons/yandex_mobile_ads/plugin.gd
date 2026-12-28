@tool
extends EditorPlugin

const ExportPlugin = preload("res://addons/yandex_mobile_ads/export_plugin.gd")
var _export_plugin: EditorExportPlugin


func _enter_tree() -> void:
    var mediation := load("res://addons/yandex_mobile_ads/editor/mediation.gd")
    if mediation == null:
        push_error("Yandex Mobile Ads editor settings are missing from the installed addon.")
        return
    mediation.register_settings()
    _export_plugin = ExportPlugin.new(mediation)
    add_export_plugin(_export_plugin)


func _exit_tree() -> void:
    if _export_plugin == null:
        return
    remove_export_plugin(_export_plugin)
    _export_plugin = null
