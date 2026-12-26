"""Builds the importable plug-in SQL from src/."""
import pathlib
root = pathlib.Path(__file__).parent
PID = 7310000000000001
def q(s): return "'" + s.replace("'", "''") + "'"
def block(body): return "begin\n" + body + "\nend;\n/\n"
def call(proc, params):
    return "wwv_flow_imp_shared.%s(\n %s\n);" % (proc, "\n,".join(f"{k}=>{v}" for k, v in params))
def wid(n): return f"wwv_flow_imp.id({n})"
def lines(text): return "wwv_flow_string.join(wwv_flow_t_varchar2(\n" + ",\n".join(q(l) for l in text.splitlines()) + "))"

out = ["""prompt --application/set_environment
set define off verify off feedback off
whenever sqlerror exit sql.sqlcode rollback
""", block("""wwv_flow_imp.import_begin (
 p_version_yyyy_mm_dd=>'2024.11.30'
,p_release=>'24.2.0'
,p_default_workspace_id=>7310000000000000
,p_default_application_id=>100
,p_default_id_offset=>0
,p_default_owner=>'WKSP_PAGEWIZARD'
);"""), block("  wwv_flow_imp.g_mode := 'REPLACE';")]

out.append(block(call("create_plugin", [
    ("p_id", wid(PID)), ("p_plugin_type", "'REGION TYPE'"), ("p_name", "'COM.PAGEWIZARD.REGION'"),
    ("p_display_name", "'Page Wizard'"),
    ("p_javascript_file_urls", "'#PLUGIN_FILES#page-wizard.js'"),
    ("p_css_file_urls", "'#PLUGIN_FILES#page-wizard.css'"),
    ("p_plsql_code", lines((root / "src/render.sql").read_text())),
    ("p_api_version", "3"), ("p_render_function", "'render'"),
    ("p_substitute_attributes", "true"), ("p_subscribe_plugin_settings", "true"),
    ("p_version_identifier", "'1.2.0'"), ("p_files_version", "4")])))

# static id, prompt, type, default, help
ATTRS = [
 ("sql_query", "SQL Query", "SQL", None, "Columns: SEQUENCE_NO, LABEL, STATIC_ID."),
 ("button_position", "Button Position", "SELECT LIST", "sides", "Beside the stepper, or below the mapped region."),
 ("show_checkmark", "Checkmark on Completed Steps", "CHECKBOX", "Y", None),
 ("show_hints", "Show Shortcut Hints", "CHECKBOX", "Y", None),
 ("validate_items", "Validate Items Before Next", "CHECKBOX", "Y", "Runs client-side item validation for the current step."),
 ("callback", "Validation Callback", "TEXT", "beforePageWizardNext", "Global JavaScript function name. Return false, or a Promise of false, to block."),
 ("inherit_theme", "Inherit Theme Colors", "CHECKBOX", "Y", "Switch off to use the colors below."),
] + [(i, p, "TEXT", None, "CSS color or var(--name). Used when Inherit Theme Colors is off.") for i, p in [
 ("primary_color", "Active Step Color"), ("completed_color", "Completed Step Color"),
 ("upcoming_color", "Upcoming Step Color"), ("line_color", "Progress Line Color"),
 ("label_color", "Step Label Color"), ("active_label_color", "Active Label Color"),
 ("prev_button_color", "Previous Button Color"), ("next_button_color", "Next Button Color"),
 ("button_text_color", "Button Text Color")]
] + [(i, p, "TEXT", None, "Number (pixels) or CSS length.") for i, p in [
 ("circle_size", "Step Circle Size"), ("font_size", "Step Label Font Size"),
 ("step_spacing", "Stepper Spacing"), ("border_radius", "Button Border Radius")]]
ATTRS.append(("orientation", "Orientation", "SELECT LIST", "horizontal", "Horizontal stepper, or vertical for a side column."))
LOVS = {"button_position": [("Beside stepper", "sides"), ("Below region", "below")],
        "orientation": [("Horizontal", "horizontal"), ("Vertical", "vertical")]}

for n, (sid, prompt, typ, default, hlp) in enumerate(ATTRS, 1):
    aid = PID + 100 + n
    p = [("p_id", wid(aid)), ("p_plugin_id", wid(PID)), ("p_attribute_scope", "'COMPONENT'"),
         ("p_attribute_sequence", str(n)), ("p_display_sequence", str(15 if sid == "orientation" else n * 10)),
         ("p_static_id", q(sid)), ("p_prompt", q(prompt)), ("p_attribute_type", q(typ)),
         ("p_is_required", "true" if sid == "sql_query" else "false"), ("p_is_translatable", "false")]
    if default: p.append(("p_default_value", q(default)))
    if typ == "SELECT LIST": p.append(("p_lov_type", "'STATIC'"))
    if hlp: p.append(("p_help_text", q(hlp)))
    body = call("create_plugin_attribute", p)
    if typ == "SELECT LIST":
        for k, (label, val) in enumerate(LOVS[sid], 1):
            body += "\n" + call("create_plugin_attr_value", [("p_id", wid(aid * 10 + k)),
                ("p_plugin_attribute_id", wid(aid)), ("p_display_sequence", str(k * 10)),
                ("p_display_value", q(label)), ("p_return_value", q(val))])
    out.append(block(body))

for n, (name, mime) in enumerate([("page-wizard.js", "text/javascript"), ("page-wizard.css", "text/css")], 1):
    hexs = (root / "src" / name).read_bytes().hex().upper()
    chunks = [hexs[i:i + 200] for i in range(0, len(hexs), 200)]
    out.append(block("wwv_flow_imp.g_varchar2_table := wwv_flow_imp.empty_varchar2_table;\n" +
        "\n".join(f"wwv_flow_imp.g_varchar2_table({i}) := '{c}';" for i, c in enumerate(chunks, 1))))
    out.append(block(call("create_plugin_file", [("p_id", wid(PID + 500 + n)), ("p_plugin_id", wid(PID)),
        ("p_file_name", q(name)), ("p_mime_type", q(mime)), ("p_file_charset", "'utf-8'"),
        ("p_file_content", "wwv_flow_imp.varchar2_to_blob(wwv_flow_imp.g_varchar2_table)")])))

out.append(block("""wwv_flow_imp.import_end(p_auto_install_sup_obj => nvl(wwv_flow_application_install.get_auto_install_sup_obj, false));
commit;"""))
out.append("set verify on feedback on define on\nprompt  ...done\n")
(root / "region_type_plugin_page_wizard.sql").write_text("".join(out))
