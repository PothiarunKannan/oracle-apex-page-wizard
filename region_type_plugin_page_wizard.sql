prompt --application/set_environment
set define off verify off feedback off
whenever sqlerror exit sql.sqlcode rollback
begin
wwv_flow_imp.import_begin (
 p_version_yyyy_mm_dd=>'2024.11.30'
,p_release=>'24.2.0'
,p_default_workspace_id=>7310000000000000
,p_default_application_id=>100
,p_default_id_offset=>0
,p_default_owner=>'WKSP_PAGEWIZARD'
);
end;
/
begin
  wwv_flow_imp.g_mode := 'REPLACE';
end;
/
begin
wwv_flow_imp_shared.create_plugin(
 p_id=>wwv_flow_imp.id(7310000000000001)
,p_plugin_type=>'REGION TYPE'
,p_name=>'COM.PAGEWIZARD.REGION'
,p_display_name=>'Page Wizard'
,p_javascript_file_urls=>'#PLUGIN_FILES#page-wizard.js'
,p_css_file_urls=>'#PLUGIN_FILES#page-wizard.css'
,p_plsql_code=>wwv_flow_string.join(wwv_flow_t_varchar2(
'procedure render (',
'    p_plugin in            apex_plugin.t_plugin,',
'    p_region in            apex_plugin.t_region,',
'    p_param  in            apex_plugin.t_region_render_param,',
'    p_result in out nocopy apex_plugin.t_region_render_result )',
'is',
'    l_context  apex_exec.t_context;',
'    l_sql      varchar2(32767);',
'    l_seq_col  pls_integer;',
'    l_lbl_col  pls_integer;',
'    l_id_col   pls_integer;',
'    l_steps    json_array_t  := json_array_t();',
'    l_config   json_object_t := json_object_t();',
'    l_theme    json_object_t := json_object_t();',
'    l_step     json_object_t;',
'    type t_seen is table of boolean index by varchar2(255);',
'    l_seqs     t_seen;',
'    l_ids      t_seen;',
'    l_seq      number;',
'    l_label    varchar2(4000);',
'    l_id       varchar2(255);',
'    l_row      pls_integer := 0;',
'    l_count    pls_integer;',
'    l_errors   varchar2(32767);',
'    l_hide     varchar2(32767);',
'    l_dom_id   varchar2(300) := p_region.static_id;',
'',
'    function attr ( p_name in varchar2 ) return varchar2 is',
'    begin',
'        return p_region.attributes.get_varchar2(p_name);',
'    end attr;',
'',
'    procedure add_error ( p_message in varchar2 ) is',
'    begin',
'        if nvl(length(l_errors), 0) < 30000 then',
'            l_errors := l_errors || ''<li>'' || apex_escape.html(p_message) || ''</li>'';',
'        end if;',
'    end add_error;',
'',
'    procedure add_theme ( p_key in varchar2, p_attr in varchar2, p_suffix in varchar2 default null ) is',
'        l_value varchar2(4000) := trim(attr(p_attr));',
'    begin',
'        if l_value is null then',
'            return;',
'        end if;',
'        -- letters, digits and CSS colour / length punctuation only',
'        if not regexp_like(l_value, ''^[a-zA-Z0-9#(),.% _-]+$'') then',
'            add_error(''Attribute '' || p_attr || '' has an invalid CSS value.'');',
'            return;',
'        end if;',
'        if p_suffix is not null and regexp_like(l_value, ''^[0-9.]+$'') then',
'            l_value := l_value || p_suffix;',
'        end if;',
'        l_theme.put(p_key, l_value);',
'    end add_theme;',
'begin',
'    l_sql := rtrim(trim(both chr(10) from trim(attr(''sql_query''))), ''; '' || chr(9) || chr(10) || chr(13));',
'',
'    l_context := apex_exec.open_query_context(',
'                     p_location  => apex_exec.c_location_local_db,',
'                     p_sql_query => l_sql );',
'    l_seq_col := apex_exec.get_column_position(l_context, ''SEQUENCE_NO'', p_is_required => true);',
'    l_lbl_col := apex_exec.get_column_position(l_context, ''LABEL'',       p_is_required => true);',
'    l_id_col  := apex_exec.get_column_position(l_context, ''STATIC_ID'',   p_is_required => true);',
'',
'    -- steps are ordered by SEQUENCE_NO here, so ORDER BY in the query is optional',
'    declare',
'        type t_step is record ( label varchar2(4000), static_id varchar2(255) );',
'        type t_sorted is table of t_step index by pls_integer;',
'        l_sorted t_sorted;',
'        i        pls_integer;',
'    begin',
'        while apex_exec.next_row(l_context) loop',
'            l_row   := l_row + 1;',
'            l_seq   := apex_exec.get_number(l_context, l_seq_col);',
'            l_label := trim(apex_exec.get_varchar2(l_context, l_lbl_col));',
'            l_id    := trim(apex_exec.get_varchar2(l_context, l_id_col));',
'',
'            if l_seq is null or l_seq <> trunc(l_seq) then',
'                add_error(''Row '' || l_row || '': SEQUENCE_NO must be a whole number.'');',
'            elsif l_seqs.exists(to_char(l_seq)) then',
'                add_error(''Row '' || l_row || '': duplicate SEQUENCE_NO '' || l_seq || ''.'');',
'            end if;',
'            if l_label is null then',
'                add_error(''Row '' || l_row || '': LABEL is null.'');',
'            end if;',
'            if l_id is null then',
'                add_error(''Row '' || l_row || '': STATIC_ID is null.'');',
'            elsif l_ids.exists(l_id) then',
'                add_error(''Row '' || l_row || '': duplicate STATIC_ID '' || l_id || ''.'');',
'            elsif l_id = p_region.static_id then',
'                add_error(''Row '' || l_row || '': the wizard cannot be one of its own steps.'');',
'            else',
'                l_ids(l_id) := true;',
'                select count(*)',
'                  into l_count',
'                  from apex_application_page_regions',
'                 where application_id = apex_application.g_flow_id',
'                   and page_id in (apex_application.g_flow_step_id, 0)',
'                   and static_id = l_id;',
'                if l_count = 0 then',
'                    add_error(''Row '' || l_row || '': no region with Static ID '' || l_id || '' on this page.'');',
'                end if;',
'            end if;',
'',
'            if l_seq = trunc(l_seq) then',
'                l_seqs(to_char(l_seq)) := true;',
'                l_sorted(l_seq).label     := l_label;',
'                l_sorted(l_seq).static_id := l_id;',
'            end if;',
'        end loop;',
'',
'        if l_row = 0 then',
'            add_error(''The SQL query returned no rows.'');',
'        end if;',
'',
'        i := l_sorted.first;',
'        while i is not null loop',
'            l_step := json_object_t();',
'            l_step.put(''label'',    l_sorted(i).label);',
'            l_step.put(''staticId'', l_sorted(i).static_id);',
'            l_steps.append(l_step);',
'            if i <> l_sorted.first then',
'                l_hide := l_hide || case when l_hide is not null then '','' end',
'                          || ''[id="'' || apex_escape.html_attribute(l_sorted(i).static_id) || ''"]'';',
'            end if;',
'            i := l_sorted.next(i);',
'        end loop;',
'    end;',
'    apex_exec.close(l_context);',
'',
'    if nvl(attr(''inherit_theme''), ''Y'') = ''N'' then',
'        add_theme(''primary'',     ''primary_color'');',
'        add_theme(''success'',     ''completed_color'');',
'        add_theme(''upcoming'',    ''upcoming_color'');',
'        add_theme(''line'',        ''line_color'');',
'        add_theme(''text'',        ''label_color'');',
'        add_theme(''active-text'', ''active_label_color'');',
'        add_theme(''prev'',        ''prev_button_color'');',
'        add_theme(''next'',        ''next_button_color'');',
'        add_theme(''btn-text'',    ''button_text_color'');',
'    end if;',
'    add_theme(''size'',    ''circle_size'',   ''px'');',
'    add_theme(''font'',    ''font_size'',     ''px'');',
'    add_theme(''spacing'', ''step_spacing'',  ''px'');',
'    add_theme(''radius'',  ''border_radius'', ''px'');',
'',
'    if l_errors is not null then',
'        apex_debug.error(''Page Wizard %s: %s'', p_region.static_id, substr(l_errors, 1, 3000));',
'        sys.htp.p(''<div class="apw apw-error" role="alert"><strong>Page Wizard is not configured correctly.</strong>''',
'            || case when v(''APX_BLDR_SESSION'') is not null then ''<ul>'' || l_errors || ''</ul>'' end',
'            || ''</div>'');',
'        return;',
'    end if;',
'',
'    -- hide later steps before first paint; the script removes this tag',
'    if l_hide is not null then',
'        sys.htp.p(''<style id="'' || apex_escape.html_attribute(l_dom_id) || ''_apw_pre">'' || l_hide || ''{display:none}</style>'');',
'    end if;',
'    sys.htp.p(''<div id="'' || apex_escape.html_attribute(l_dom_id) || ''_apw" class="apw"></div>'');',
'',
'    l_config.put(''regionId'',      p_region.static_id);',
'    l_config.put(''steps'',         l_steps);',
'    l_config.put(''theme'',         l_theme);',
'    l_config.put(''orientation'',   nvl(attr(''orientation''), ''horizontal''));',
'    l_config.put(''buttons'',       nvl(attr(''button_position''), ''sides''));',
'    l_config.put(''checkmark'',     nvl(attr(''show_checkmark''), ''Y'') = ''Y'');',
'    l_config.put(''hints'',         nvl(attr(''show_hints''), ''Y'') = ''Y'');',
'    l_config.put(''validateItems'', nvl(attr(''validate_items''), ''Y'') = ''Y'');',
'    l_config.put(''callback'',      nvl(attr(''callback''), ''beforePageWizardNext''));',
'',
'    apex_javascript.add_onload_code(',
'        ''apex.pageWizard.init('' || replace(l_config.to_string, ''<'', ''\u003c'') || '');'' );',
'exception',
'    when others then',
'        apex_exec.close(l_context);',
'        raise;',
'end render;'))
,p_api_version=>3
,p_render_function=>'render'
,p_substitute_attributes=>true
,p_subscribe_plugin_settings=>true
,p_version_identifier=>'1.2.0'
,p_files_version=>4
);
end;
/
begin
wwv_flow_imp_shared.create_plugin_attribute(
 p_id=>wwv_flow_imp.id(7310000000000102)
,p_plugin_id=>wwv_flow_imp.id(7310000000000001)
,p_attribute_scope=>'COMPONENT'
,p_attribute_sequence=>1
,p_display_sequence=>10
,p_static_id=>'sql_query'
,p_prompt=>'SQL Query'
,p_attribute_type=>'SQL'
,p_is_required=>true
,p_is_translatable=>false
,p_help_text=>'Columns: SEQUENCE_NO, LABEL, STATIC_ID.'
);
end;
/
begin
wwv_flow_imp_shared.create_plugin_attribute(
 p_id=>wwv_flow_imp.id(7310000000000103)
,p_plugin_id=>wwv_flow_imp.id(7310000000000001)
,p_attribute_scope=>'COMPONENT'
,p_attribute_sequence=>2
,p_display_sequence=>20
,p_static_id=>'button_position'
,p_prompt=>'Button Position'
,p_attribute_type=>'SELECT LIST'
,p_is_required=>false
,p_is_translatable=>false
,p_default_value=>'sides'
,p_lov_type=>'STATIC'
,p_help_text=>'Beside the stepper, or below the mapped region.'
);
wwv_flow_imp_shared.create_plugin_attr_value(
 p_id=>wwv_flow_imp.id(73100000000001031)
,p_plugin_attribute_id=>wwv_flow_imp.id(7310000000000103)
,p_display_sequence=>10
,p_display_value=>'Beside stepper'
,p_return_value=>'sides'
);
wwv_flow_imp_shared.create_plugin_attr_value(
 p_id=>wwv_flow_imp.id(73100000000001032)
,p_plugin_attribute_id=>wwv_flow_imp.id(7310000000000103)
,p_display_sequence=>20
,p_display_value=>'Below region'
,p_return_value=>'below'
);
end;
/
begin
wwv_flow_imp_shared.create_plugin_attribute(
 p_id=>wwv_flow_imp.id(7310000000000104)
,p_plugin_id=>wwv_flow_imp.id(7310000000000001)
,p_attribute_scope=>'COMPONENT'
,p_attribute_sequence=>3
,p_display_sequence=>30
,p_static_id=>'show_checkmark'
,p_prompt=>'Checkmark on Completed Steps'
,p_attribute_type=>'CHECKBOX'
,p_is_required=>false
,p_is_translatable=>false
,p_default_value=>'Y'
);
end;
/
begin
wwv_flow_imp_shared.create_plugin_attribute(
 p_id=>wwv_flow_imp.id(7310000000000105)
,p_plugin_id=>wwv_flow_imp.id(7310000000000001)
,p_attribute_scope=>'COMPONENT'
,p_attribute_sequence=>4
,p_display_sequence=>40
,p_static_id=>'show_hints'
,p_prompt=>'Show Shortcut Hints'
,p_attribute_type=>'CHECKBOX'
,p_is_required=>false
,p_is_translatable=>false
,p_default_value=>'Y'
);
end;
/
begin
wwv_flow_imp_shared.create_plugin_attribute(
 p_id=>wwv_flow_imp.id(7310000000000106)
,p_plugin_id=>wwv_flow_imp.id(7310000000000001)
,p_attribute_scope=>'COMPONENT'
,p_attribute_sequence=>5
,p_display_sequence=>50
,p_static_id=>'validate_items'
,p_prompt=>'Validate Items Before Next'
,p_attribute_type=>'CHECKBOX'
,p_is_required=>false
,p_is_translatable=>false
,p_default_value=>'Y'
,p_help_text=>'Runs client-side item validation for the current step.'
);
end;
/
begin
wwv_flow_imp_shared.create_plugin_attribute(
 p_id=>wwv_flow_imp.id(7310000000000107)
,p_plugin_id=>wwv_flow_imp.id(7310000000000001)
,p_attribute_scope=>'COMPONENT'
,p_attribute_sequence=>6
,p_display_sequence=>60
,p_static_id=>'callback'
,p_prompt=>'Validation Callback'
,p_attribute_type=>'TEXT'
,p_is_required=>false
,p_is_translatable=>false
,p_default_value=>'beforePageWizardNext'
,p_help_text=>'Global JavaScript function name. Return false, or a Promise of false, to block.'
);
end;
/
begin
wwv_flow_imp_shared.create_plugin_attribute(
 p_id=>wwv_flow_imp.id(7310000000000108)
,p_plugin_id=>wwv_flow_imp.id(7310000000000001)
,p_attribute_scope=>'COMPONENT'
,p_attribute_sequence=>7
,p_display_sequence=>70
,p_static_id=>'inherit_theme'
,p_prompt=>'Inherit Theme Colors'
,p_attribute_type=>'CHECKBOX'
,p_is_required=>false
,p_is_translatable=>false
,p_default_value=>'Y'
,p_help_text=>'Switch off to use the colors below.'
);
end;
/
begin
wwv_flow_imp_shared.create_plugin_attribute(
 p_id=>wwv_flow_imp.id(7310000000000109)
,p_plugin_id=>wwv_flow_imp.id(7310000000000001)
,p_attribute_scope=>'COMPONENT'
,p_attribute_sequence=>8
,p_display_sequence=>80
,p_static_id=>'primary_color'
,p_prompt=>'Active Step Color'
,p_attribute_type=>'TEXT'
,p_is_required=>false
,p_is_translatable=>false
,p_help_text=>'CSS color or var(--name). Used when Inherit Theme Colors is off.'
);
end;
/
begin
wwv_flow_imp_shared.create_plugin_attribute(
 p_id=>wwv_flow_imp.id(7310000000000110)
,p_plugin_id=>wwv_flow_imp.id(7310000000000001)
,p_attribute_scope=>'COMPONENT'
,p_attribute_sequence=>9
,p_display_sequence=>90
,p_static_id=>'completed_color'
,p_prompt=>'Completed Step Color'
,p_attribute_type=>'TEXT'
,p_is_required=>false
,p_is_translatable=>false
,p_help_text=>'CSS color or var(--name). Used when Inherit Theme Colors is off.'
);
end;
/
begin
wwv_flow_imp_shared.create_plugin_attribute(
 p_id=>wwv_flow_imp.id(7310000000000111)
,p_plugin_id=>wwv_flow_imp.id(7310000000000001)
,p_attribute_scope=>'COMPONENT'
,p_attribute_sequence=>10
,p_display_sequence=>100
,p_static_id=>'upcoming_color'
,p_prompt=>'Upcoming Step Color'
,p_attribute_type=>'TEXT'
,p_is_required=>false
,p_is_translatable=>false
,p_help_text=>'CSS color or var(--name). Used when Inherit Theme Colors is off.'
);
end;
/
begin
wwv_flow_imp_shared.create_plugin_attribute(
 p_id=>wwv_flow_imp.id(7310000000000112)
,p_plugin_id=>wwv_flow_imp.id(7310000000000001)
,p_attribute_scope=>'COMPONENT'
,p_attribute_sequence=>11
,p_display_sequence=>110
,p_static_id=>'line_color'
,p_prompt=>'Progress Line Color'
,p_attribute_type=>'TEXT'
,p_is_required=>false
,p_is_translatable=>false
,p_help_text=>'CSS color or var(--name). Used when Inherit Theme Colors is off.'
);
end;
/
begin
wwv_flow_imp_shared.create_plugin_attribute(
 p_id=>wwv_flow_imp.id(7310000000000113)
,p_plugin_id=>wwv_flow_imp.id(7310000000000001)
,p_attribute_scope=>'COMPONENT'
,p_attribute_sequence=>12
,p_display_sequence=>120
,p_static_id=>'label_color'
,p_prompt=>'Step Label Color'
,p_attribute_type=>'TEXT'
,p_is_required=>false
,p_is_translatable=>false
,p_help_text=>'CSS color or var(--name). Used when Inherit Theme Colors is off.'
);
end;
/
begin
wwv_flow_imp_shared.create_plugin_attribute(
 p_id=>wwv_flow_imp.id(7310000000000114)
,p_plugin_id=>wwv_flow_imp.id(7310000000000001)
,p_attribute_scope=>'COMPONENT'
,p_attribute_sequence=>13
,p_display_sequence=>130
,p_static_id=>'active_label_color'
,p_prompt=>'Active Label Color'
,p_attribute_type=>'TEXT'
,p_is_required=>false
,p_is_translatable=>false
,p_help_text=>'CSS color or var(--name). Used when Inherit Theme Colors is off.'
);
end;
/
begin
wwv_flow_imp_shared.create_plugin_attribute(
 p_id=>wwv_flow_imp.id(7310000000000115)
,p_plugin_id=>wwv_flow_imp.id(7310000000000001)
,p_attribute_scope=>'COMPONENT'
,p_attribute_sequence=>14
,p_display_sequence=>140
,p_static_id=>'prev_button_color'
,p_prompt=>'Previous Button Color'
,p_attribute_type=>'TEXT'
,p_is_required=>false
,p_is_translatable=>false
,p_help_text=>'CSS color or var(--name). Used when Inherit Theme Colors is off.'
);
end;
/
begin
wwv_flow_imp_shared.create_plugin_attribute(
 p_id=>wwv_flow_imp.id(7310000000000116)
,p_plugin_id=>wwv_flow_imp.id(7310000000000001)
,p_attribute_scope=>'COMPONENT'
,p_attribute_sequence=>15
,p_display_sequence=>150
,p_static_id=>'next_button_color'
,p_prompt=>'Next Button Color'
,p_attribute_type=>'TEXT'
,p_is_required=>false
,p_is_translatable=>false
,p_help_text=>'CSS color or var(--name). Used when Inherit Theme Colors is off.'
);
end;
/
begin
wwv_flow_imp_shared.create_plugin_attribute(
 p_id=>wwv_flow_imp.id(7310000000000117)
,p_plugin_id=>wwv_flow_imp.id(7310000000000001)
,p_attribute_scope=>'COMPONENT'
,p_attribute_sequence=>16
,p_display_sequence=>160
,p_static_id=>'button_text_color'
,p_prompt=>'Button Text Color'
,p_attribute_type=>'TEXT'
,p_is_required=>false
,p_is_translatable=>false
,p_help_text=>'CSS color or var(--name). Used when Inherit Theme Colors is off.'
);
end;
/
begin
wwv_flow_imp_shared.create_plugin_attribute(
 p_id=>wwv_flow_imp.id(7310000000000118)
,p_plugin_id=>wwv_flow_imp.id(7310000000000001)
,p_attribute_scope=>'COMPONENT'
,p_attribute_sequence=>17
,p_display_sequence=>170
,p_static_id=>'circle_size'
,p_prompt=>'Step Circle Size'
,p_attribute_type=>'TEXT'
,p_is_required=>false
,p_is_translatable=>false
,p_help_text=>'Number (pixels) or CSS length.'
);
end;
/
begin
wwv_flow_imp_shared.create_plugin_attribute(
 p_id=>wwv_flow_imp.id(7310000000000119)
,p_plugin_id=>wwv_flow_imp.id(7310000000000001)
,p_attribute_scope=>'COMPONENT'
,p_attribute_sequence=>18
,p_display_sequence=>180
,p_static_id=>'font_size'
,p_prompt=>'Step Label Font Size'
,p_attribute_type=>'TEXT'
,p_is_required=>false
,p_is_translatable=>false
,p_help_text=>'Number (pixels) or CSS length.'
);
end;
/
begin
wwv_flow_imp_shared.create_plugin_attribute(
 p_id=>wwv_flow_imp.id(7310000000000120)
,p_plugin_id=>wwv_flow_imp.id(7310000000000001)
,p_attribute_scope=>'COMPONENT'
,p_attribute_sequence=>19
,p_display_sequence=>190
,p_static_id=>'step_spacing'
,p_prompt=>'Stepper Spacing'
,p_attribute_type=>'TEXT'
,p_is_required=>false
,p_is_translatable=>false
,p_help_text=>'Number (pixels) or CSS length.'
);
end;
/
begin
wwv_flow_imp_shared.create_plugin_attribute(
 p_id=>wwv_flow_imp.id(7310000000000121)
,p_plugin_id=>wwv_flow_imp.id(7310000000000001)
,p_attribute_scope=>'COMPONENT'
,p_attribute_sequence=>20
,p_display_sequence=>200
,p_static_id=>'border_radius'
,p_prompt=>'Button Border Radius'
,p_attribute_type=>'TEXT'
,p_is_required=>false
,p_is_translatable=>false
,p_help_text=>'Number (pixels) or CSS length.'
);
end;
/
begin
wwv_flow_imp_shared.create_plugin_attribute(
 p_id=>wwv_flow_imp.id(7310000000000122)
,p_plugin_id=>wwv_flow_imp.id(7310000000000001)
,p_attribute_scope=>'COMPONENT'
,p_attribute_sequence=>21
,p_display_sequence=>15
,p_static_id=>'orientation'
,p_prompt=>'Orientation'
,p_attribute_type=>'SELECT LIST'
,p_is_required=>false
,p_is_translatable=>false
,p_default_value=>'horizontal'
,p_lov_type=>'STATIC'
,p_help_text=>'Horizontal stepper, or vertical for a side column.'
);
wwv_flow_imp_shared.create_plugin_attr_value(
 p_id=>wwv_flow_imp.id(73100000000001221)
,p_plugin_attribute_id=>wwv_flow_imp.id(7310000000000122)
,p_display_sequence=>10
,p_display_value=>'Horizontal'
,p_return_value=>'horizontal'
);
wwv_flow_imp_shared.create_plugin_attr_value(
 p_id=>wwv_flow_imp.id(73100000000001222)
,p_plugin_attribute_id=>wwv_flow_imp.id(7310000000000122)
,p_display_sequence=>20
,p_display_value=>'Vertical'
,p_return_value=>'vertical'
);
end;
/
begin
wwv_flow_imp.g_varchar2_table := wwv_flow_imp.empty_varchar2_table;
wwv_flow_imp.g_varchar2_table(1) := '2F2A20506167652057697A61726420312E322E30202D204150455820726567696F6E20706C75672D696E2072756E74696D65202A2F0A2866756E6374696F6E20286170657829207B0A20202775736520737472696374273B0A202076617220696E737461';
wwv_flow_imp.g_varchar2_table(2) := '6E636573203D206E6577204D617028293B0A2020766172206B657973426F756E64203D2066616C73653B0A0A202066756E6374696F6E20656C287461672C20636C732C207465787429207B0A20202020766172206E203D20646F63756D656E742E637265';
wwv_flow_imp.g_varchar2_table(3) := '617465456C656D656E7428746167293B0A2020202069662028636C7329207B206E2E636C6173734E616D65203D20636C733B207D0A20202020696620287465787420213D3D20756E646566696E656429207B206E2E74657874436F6E74656E74203D2074';
wwv_flow_imp.g_varchar2_table(4) := '6578743B207D0A2020202072657475726E206E3B0A20207D0A0A202066756E6374696F6E2057697A6172642863666729207B0A20202020746869732E636667203D206366673B0A20202020746869732E6964203D206366672E726567696F6E49643B0A20';
wwv_flow_imp.g_varchar2_table(5) := '202020746869732E726F6F74203D20646F63756D656E742E676574456C656D656E7442794964286366672E726567696F6E4964202B20275F61707727293B0A20202020746869732E7374657073203D206366672E73746570733B0A20202020746869732E';
wwv_flow_imp.g_varchar2_table(6) := '696E646578203D20303B0A20202020746869732E6C6F636B73203D207B206E6578743A2066616C73652C2070726576696F75733A2066616C7365207D3B0A20202020746869732E76616C696461746F72203D206E756C6C3B0A20202020746869732E6275';
wwv_flow_imp.g_varchar2_table(7) := '7379203D2066616C73653B0A20202020746869732E6F62736572766572203D206E756C6C3B0A20207D0A0A202057697A6172642E70726F746F747970652E726567696F6E73203D2066756E6374696F6E202829207B0A2020202072657475726E20746869';
wwv_flow_imp.g_varchar2_table(8) := '732E73746570732E6D61702866756E6374696F6E20287329207B2072657475726E20646F63756D656E742E676574456C656D656E744279496428732E7374617469634964293B207D293B0A20207D3B0A0A202057697A6172642E70726F746F747970652E';
wwv_flow_imp.g_varchar2_table(9) := '6D6F756E74203D2066756E6374696F6E202829207B0A202020207661722073656C66203D20746869732C2063203D20746869732E6366672C20726F6F74203D20746869732E726F6F743B0A20202020766172206D697373696E67203D20746869732E7374';
wwv_flow_imp.g_varchar2_table(10) := '6570732E66696C7465722866756E6374696F6E20287329207B0A2020202020207661722072203D20646F63756D656E742E676574456C656D656E744279496428732E7374617469634964293B0A20202020202072657475726E202172207C7C20722E636F';
wwv_flow_imp.g_varchar2_table(11) := '6E7461696E7328726F6F74293B0A202020207D292E6D61702866756E6374696F6E20287329207B2072657475726E20732E73746174696349643B207D293B0A2020202076617220707265203D20646F63756D656E742E676574456C656D656E7442794964';
wwv_flow_imp.g_varchar2_table(12) := '28746869732E6964202B20275F6170775F70726527293B0A20202020696620286D697373696E672E6C656E67746829207B0A2020202020206966202870726529207B207072652E72656D6F766528293B207D0A202020202020726F6F742E74657874436F';
wwv_flow_imp.g_varchar2_table(13) := '6E74656E74203D2027506167652057697A6172643A20746865736520726567696F6E7320617265206E6F7420757361626C653A2027202B206D697373696E672E6A6F696E28272C202729202B0A2020202020202020272E20436865636B20746861742065';
wwv_flow_imp.g_varchar2_table(14) := '6163682069732072656E64657265642028636F6E646974696F6E2C20617574686F72697A6174696F6E2920616E6420646F6573206E6F7420636F6E7461696E207468652077697A6172642E273B0A202020202020726F6F742E636C6173734E616D65203D';
wwv_flow_imp.g_varchar2_table(15) := '2027617077206170772D6572726F72273B0A202020202020726F6F742E7365744174747269627574652827726F6C65272C2027616C65727427293B0A20202020202072657475726E2066616C73653B0A202020207D0A20202020726F6F742E636C617373';
wwv_flow_imp.g_varchar2_table(16) := '4E616D65203D2027617077206170772D2D27202B20632E627574746F6E73202B2028632E6F7269656E746174696F6E203D3D3D2027766572746963616C27203F2027206170772D2D766572746963616C27203A202727293B0A202020204F626A6563742E';
wwv_flow_imp.g_varchar2_table(17) := '6B65797328632E7468656D65292E666F72456163682866756E6374696F6E20286B29207B0A20202020202069662028632E7468656D655B6B5D29207B20726F6F742E7374796C652E73657450726F706572747928272D2D6170772D27202B206B2C20632E';
wwv_flow_imp.g_varchar2_table(18) := '7468656D655B6B5D293B207D0A202020207D293B0A0A2020202076617220626172203D20656C2827646976272C20276170772D62617227293B0A20202020766172206E6176203D20656C28276E6176272C20276170772D6E617627293B0A202020206E61';
wwv_flow_imp.g_varchar2_table(19) := '762E7365744174747269627574652827617269612D6C6162656C272C202757697A61726420737465707327293B0A20202020766172206C697374203D20656C28276F6C272C20276170772D737465707327293B0A20202020746869732E6974656D73203D';
wwv_flow_imp.g_varchar2_table(20) := '20746869732E73746570732E6D61702866756E6374696F6E2028732C206929207B0A202020202020766172206C69203D20656C28276C69272C20276170772D7374657027293B0A2020202020207661722062746E203D20656C2827627574746F6E272C20';
wwv_flow_imp.g_varchar2_table(21) := '276170772D7472696767657227293B0A20202020202062746E2E74797065203D2027627574746F6E273B0A20202020202062746E2E646174617365742E73746570203D2069202B20313B0A20202020202076617220646F74203D20656C28277370616E27';
wwv_flow_imp.g_varchar2_table(22) := '2C20276170772D646F7427293B0A202020202020646F742E7365744174747269627574652827617269612D68696464656E272C20277472756527293B0A202020202020646F742E617070656E644368696C6428656C28277370616E272C20276170772D6E';
wwv_flow_imp.g_varchar2_table(23) := '756D272C20537472696E672869202B20312929293B0A20202020202069662028632E636865636B6D61726B29207B20646F742E617070656E644368696C6428656C28277370616E272C20276170772D636865636B272C20275C75323731332729293B207D';
wwv_flow_imp.g_varchar2_table(24) := '0A20202020202062746E2E617070656E644368696C6428646F74293B0A20202020202062746E2E617070656E644368696C6428656C28277370616E272C20276170772D6C6162656C272C20732E6C6162656C29293B0A2020202020206C692E617070656E';
wwv_flow_imp.g_varchar2_table(25) := '644368696C642862746E293B0A2020202020206C6973742E617070656E644368696C64286C69293B0A20202020202072657475726E206C693B0A202020207D293B0A202020206E61762E617070656E644368696C64286C697374293B0A0A202020206675';
wwv_flow_imp.g_varchar2_table(26) := '6E6374696F6E20627574746F6E28616374696F6E2C20746578742C206172726F7729207B0A2020202020207661722062203D20656C2827627574746F6E272C20276170772D62746E206170772D62746E2D2D27202B20616374696F6E293B0A2020202020';
wwv_flow_imp.g_varchar2_table(27) := '20622E74797065203D2027627574746F6E273B0A202020202020622E646174617365742E617077416374696F6E203D20616374696F6E3B0A2020202020207661722061203D20656C28277370616E272C2027272C206172726F77293B0A20202020202061';
wwv_flow_imp.g_varchar2_table(28) := '2E7365744174747269627574652827617269612D68696464656E272C20277472756527293B0A2020202020207661722074203D20656C28277370616E272C2027272C2074657874293B0A20202020202069662028616374696F6E203D3D3D202770726576';
wwv_flow_imp.g_varchar2_table(29) := '696F75732729207B20622E617070656E6428612C2074293B207D20656C7365207B20622E617070656E6428742C2061293B207D0A20202020202072657475726E20623B0A202020207D0A20202020746869732E7072657642746E203D20627574746F6E28';
wwv_flow_imp.g_varchar2_table(30) := '2770726576696F7573272C202750726576696F7573272C20275C753231393027293B0A20202020746869732E6E65787442746E203D20627574746F6E28276E657874272C20274E657874272C20275C753231393227293B0A20202020746869732E6C6976';
wwv_flow_imp.g_varchar2_table(31) := '65203D20656C2827646976272C20276170772D737227293B0A20202020746869732E6C6976652E7365744174747269627574652827617269612D6C697665272C2027706F6C69746527293B0A20202020746869732E7363726F6C6C6572203D206E61763B';
wwv_flow_imp.g_varchar2_table(32) := '0A0A202020206261722E617070656E644368696C64286E6176293B0A20202020726F6F742E74657874436F6E74656E74203D2027273B0A20202020726F6F742E617070656E64286261722C20746869732E6C697665293B0A2020202069662028632E6869';
wwv_flow_imp.g_varchar2_table(33) := '6E747329207B0A2020202020207661722068696E7473203D20656C282770272C20276170772D68696E747327293B0A2020202020205B5B275C7532313932272C20274E657874275D2C205B275C7532313930272C202750726576696F7573275D5D2E666F';
wwv_flow_imp.g_varchar2_table(34) := '72456163682866756E6374696F6E20286829207B0A20202020202020207661722067203D20656C28277370616E27293B0A2020202020202020672E617070656E6428656C28276B6264272C2027272C2027416C7427292C2027202B20272C20656C28276B';
wwv_flow_imp.g_varchar2_table(35) := '6264272C2027272C2027536869667427292C2027202B20272C20656C28276B6264272C2027272C20685B305D292C202720272C20656C28277374726F6E67272C2027272C20685B315D29293B0A202020202020202068696E74732E617070656E64436869';
wwv_flow_imp.g_varchar2_table(36) := '6C642867293B0A2020202020207D293B0A202020202020726F6F742E617070656E644368696C642868696E7473293B0A202020207D0A0A2020202069662028632E6F7269656E746174696F6E203D3D3D2027766572746963616C2729207B20746869732E';
wwv_flow_imp.g_varchar2_table(37) := '646F636B28293B207D0A0A2020202069662028632E627574746F6E73203D3D3D202762656C6F772729207B0A2020202020202F2F20706C6163652074686520627574746F6E20726F7720616674657220746865206C617374206D61707065642072656769';
wwv_flow_imp.g_varchar2_table(38) := '6F6E20696E20646F63756D656E74206F726465720A202020202020766172206C617374203D20746869732E726567696F6E7328292E7265647563652866756E6374696F6E2028612C206229207B0A202020202020202072657475726E20612E636F6D7061';
wwv_flow_imp.g_varchar2_table(39) := '7265446F63756D656E74506F736974696F6E2862292026204E6F64652E444F43554D454E545F504F534954494F4E5F464F4C4C4F57494E47203F2062203A20613B0A2020202020207D293B0A202020202020746869732E666F6F746572203D20656C2827';
wwv_flow_imp.g_varchar2_table(40) := '646976272C2027617077206170772D666F6F74657227293B0A202020202020746869732E666F6F7465722E7374796C652E63737354657874203D20726F6F742E7374796C652E637373546578743B0A202020202020746869732E666F6F7465722E617070';
wwv_flow_imp.g_varchar2_table(41) := '656E6428746869732E7072657642746E2C20746869732E6E65787442746E293B0A2020202020206C6173742E616674657228746869732E666F6F746572293B0A202020207D20656C7365207B0A2020202020206261722E70726570656E6428746869732E';
wwv_flow_imp.g_varchar2_table(42) := '7072657642746E293B0A2020202020206261722E617070656E6428746869732E6E65787442746E293B0A202020207D0A0A20202020746869732E6F6E436C69636B203D2066756E6374696F6E20286529207B0A2020202020207661722062203D20652E74';
wwv_flow_imp.g_varchar2_table(43) := '61726765742E636C6F736573742827627574746F6E27293B0A20202020202069662028216229207B2072657475726E3B207D0A20202020202069662028622E646174617365742E7374657029207B2073656C662E676F546F53746570284E756D62657228';
wwv_flow_imp.g_varchar2_table(44) := '622E646174617365742E7374657029293B207D0A202020202020656C73652069662028622E646174617365742E617077416374696F6E203D3D3D20276E6578742729207B2073656C662E6E65787428293B207D0A202020202020656C7365206966202862';
wwv_flow_imp.g_varchar2_table(45) := '2E646174617365742E617077416374696F6E203D3D3D202770726576696F75732729207B2073656C662E70726576696F757328293B207D0A202020207D3B0A20202020726F6F742E6164644576656E744C697374656E65722827636C69636B272C207468';
wwv_flow_imp.g_varchar2_table(46) := '69732E6F6E436C69636B293B0A2020202069662028746869732E666F6F74657229207B20746869732E666F6F7465722E6164644576656E744C697374656E65722827636C69636B272C20746869732E6F6E436C69636B293B207D0A0A202020202F2F2041';
wwv_flow_imp.g_varchar2_table(47) := '72726F77202F20486F6D65202F20456E64206D6F766520666F637573206265747765656E207374657020627574746F6E730A202020206E61762E6164644576656E744C697374656E657228276B6579646F776E272C2066756E6374696F6E20286529207B';
wwv_flow_imp.g_varchar2_table(48) := '0A20202020202069662028652E616C744B6579207C7C20652E6374726C4B6579207C7C20652E6D6574614B657929207B2072657475726E3B207D0A2020202020207661722062746E73203D2041727261792E66726F6D286E61762E717565727953656C65';
wwv_flow_imp.g_varchar2_table(49) := '63746F72416C6C28272E6170772D747269676765722729293B0A2020202020207661722069203D2062746E732E696E6465784F6628646F63756D656E742E616374697665456C656D656E74292C206A3B0A20202020202069662028652E6B6579203D3D3D';
wwv_flow_imp.g_varchar2_table(50) := '20274172726F77526967687427207C7C20652E6B6579203D3D3D20274172726F77446F776E2729207B206A203D204D6174682E6D696E2869202B20312C2062746E732E6C656E677468202D2031293B207D0A202020202020656C73652069662028652E6B';
wwv_flow_imp.g_varchar2_table(51) := '6579203D3D3D20274172726F774C65667427207C7C20652E6B6579203D3D3D20274172726F7755702729207B206A203D204D6174682E6D61782869202D20312C2030293B207D0A202020202020656C73652069662028652E6B6579203D3D3D2027486F6D';
wwv_flow_imp.g_varchar2_table(52) := '652729207B206A203D20303B207D0A202020202020656C73652069662028652E6B6579203D3D3D2027456E642729207B206A203D2062746E732E6C656E677468202D20313B207D0A202020202020656C7365207B2072657475726E3B207D0A2020202020';
wwv_flow_imp.g_varchar2_table(53) := '20652E70726576656E7444656661756C7428293B0A20202020202062746E735B6A5D2E666F63757328293B0A202020207D293B0A0A20202020746869732E6170706C792866616C7365293B0A202020206966202870726529207B207072652E72656D6F76';
wwv_flow_imp.g_varchar2_table(54) := '6528293B207D0A20202020746869732E77617463684572726F727328293B0A2020202072657475726E20747275653B0A20207D3B0A0A20202F2F20566572746963616C206D6F64653A206F6E6520636F6E7461696E65722C2073746570706572206F6E20';
wwv_flow_imp.g_varchar2_table(55) := '746865206C65667420616E64207468652061637469766520726567696F6E206F6E207468652072696768742C0A20202F2F207768617465766572206772696420636F6C756D6E73206F7220726F77732074686520726567696F6E73207765726520676976';
wwv_flow_imp.g_varchar2_table(56) := '656E20696E20506167652044657369676E65720A202057697A6172642E70726F746F747970652E646F636B203D2066756E6374696F6E202829207B0A2020202076617220686F7374203D20646F63756D656E742E676574456C656D656E74427949642874';
wwv_flow_imp.g_varchar2_table(57) := '6869732E696429207C7C20746869732E726F6F743B0A2020202069662028686F73742E636C6F7365737428272E742D426F64792D73696465272929207B2072657475726E3B207D202F2F20616C726561647920696E20612070616765207369646520636F';
wwv_flow_imp.g_varchar2_table(58) := '6C756D6E0A20202020766172206E6F646573203D205B686F73745D2E636F6E63617428746869732E726567696F6E732829293B0A2020202076617220706172656E74203D20686F73742E706172656E74456C656D656E743B0A2020202066756E6374696F';
wwv_flow_imp.g_varchar2_table(59) := '6E20686F6C6473416C6C287029207B2072657475726E206E6F6465732E65766572792866756E6374696F6E20286E29207B2072657475726E20702E636F6E7461696E73286E293B207D293B207D0A202020207768696C65202821686F6C6473416C6C2870';
wwv_flow_imp.g_varchar2_table(60) := '6172656E742929207B20706172656E74203D20706172656E742E706172656E74456C656D656E743B207D0A2020202076617220616E63686F72203D20686F73743B0A202020207768696C652028616E63686F722E706172656E74456C656D656E7420213D';
wwv_flow_imp.g_varchar2_table(61) := '3D20706172656E7429207B20616E63686F72203D20616E63686F722E706172656E74456C656D656E743B207D0A20202020766172206C61796F7574203D20656C2827646976272C20276170772D646F636B27292C2073696465203D20656C282764697627';
wwv_flow_imp.g_varchar2_table(62) := '2C20276170772D646F636B2D7369646527292C2070616E656C203D20656C2827646976272C20276170772D646F636B2D70616E656C27293B0A202020206C61796F75742E617070656E6428736964652C2070616E656C293B0A20202020706172656E742E';
wwv_flow_imp.g_varchar2_table(63) := '696E736572744265666F7265286C61796F75742C20616E63686F72293B0A20202020746869732E6D6F766564203D206E6F6465732E6D61702866756E6374696F6E20286E2C206929207B0A202020202020766172206D61726B203D20646F63756D656E74';
wwv_flow_imp.g_varchar2_table(64) := '2E637265617465436F6D6D656E74282761707727293B0A2020202020206E2E6265666F7265286D61726B293B0A2020202020202869203F2070616E656C203A2073696465292E617070656E644368696C64286E293B0A20202020202072657475726E205B';
wwv_flow_imp.g_varchar2_table(65) := '6D61726B2C206E5D3B0A202020207D293B0A20202020746869732E6C61796F7574203D206C61796F75743B0A20207D3B0A0A20202F2F204966204150455820666C61677320616E206974656D206F6E20612068696464656E20737465702028652E672E20';
wwv_flow_imp.g_varchar2_table(66) := '6F6E207375626D6974292C206A756D7020746F207468617420737465700A202057697A6172642E70726F746F747970652E77617463684572726F7273203D2066756E6374696F6E202829207B0A202020207661722073656C66203D20746869732C207469';
wwv_flow_imp.g_varchar2_table(67) := '6D65723B0A20202020746869732E6F62736572766572203D206E6577204D75746174696F6E4F627365727665722866756E6374696F6E20286368616E67657329207B0A20202020202076617220686974203D206368616E6765732E736F6D652866756E63';
wwv_flow_imp.g_varchar2_table(68) := '74696F6E20286D29207B2072657475726E206D2E7461726765742E636C6173734C6973742E636F6E7461696E732827617065782D706167652D6974656D2D6572726F7227293B207D293B0A202020202020696620282168697429207B2072657475726E3B';
wwv_flow_imp.g_varchar2_table(69) := '207D0A202020202020636C65617254696D656F75742874696D6572293B0A20202020202074696D6572203D2073657454696D656F75742866756E6374696F6E202829207B0A2020202020202020766172207273203D2073656C662E726567696F6E732829';
wwv_flow_imp.g_varchar2_table(70) := '3B0A202020202020202066756E6374696F6E20626164287229207B2072657475726E207220262620722E717565727953656C6563746F7228272E617065782D706167652D6974656D2D6572726F7227293B207D0A20202020202020206966202862616428';
wwv_flow_imp.g_varchar2_table(71) := '72735B73656C662E696E6465785D2929207B2072657475726E3B207D0A20202020202020207661722069203D2072732E66696E64496E64657828626164293B0A20202020202020206966202869203E202D3129207B2073656C662E696E646578203D2069';
wwv_flow_imp.g_varchar2_table(72) := '3B2073656C662E6170706C792874727565293B207D0A2020202020207D2C203530293B0A202020207D293B0A20202020746869732E726567696F6E7328292E666F72456163682866756E6374696F6E20287229207B0A20202020202073656C662E6F6273';
wwv_flow_imp.g_varchar2_table(73) := '65727665722E6F62736572766528722C207B20737562747265653A20747275652C20617474726962757465733A20747275652C2061747472696275746546696C7465723A205B27636C617373275D207D293B0A202020207D293B0A20207D3B0A0A202057';
wwv_flow_imp.g_varchar2_table(74) := '697A6172642E70726F746F747970652E6170706C79203D2066756E6374696F6E2028616E6E6F756E636529207B0A202020207661722069203D20746869732E696E6465782C20746F74616C203D20746869732E73746570732E6C656E6774683B0A202020';
wwv_flow_imp.g_varchar2_table(75) := '20746869732E726567696F6E7328292E666F72456163682866756E6374696F6E2028722C206E29207B0A20202020202069662028217229207B2072657475726E3B207D0A2020202020207661722073686F77203D206E203D3D3D20692C20776173203D20';
wwv_flow_imp.g_varchar2_table(76) := '21722E636C6173734C6973742E636F6E7461696E7328276170772D68696464656E27293B0A202020202020722E636C6173734C6973742E746F67676C6528276170772D68696464656E272C202173686F77293B0A202020202020722E636C6173734C6973';
wwv_flow_imp.g_varchar2_table(77) := '742E72656D6F766528276170772D656E74657227293B0A2020202020206966202873686F7720262620616E6E6F756E636529207B20766F696420722E6F666673657457696474683B20722E636C6173734C6973742E61646428276170772D656E74657227';
wwv_flow_imp.g_varchar2_table(78) := '293B207D0A2020202020202F2F206C6574732067726964732C2063686172747320616E64206F7468657220776964676574732072652D6D656173757265207468656D73656C7665730A2020202020206966202873686F7720213D3D207761732026262061';
wwv_flow_imp.g_varchar2_table(79) := '7065782E77696467657420262620617065782E7769646765742E7574696C29207B20617065782E7769646765742E7574696C2E7669736962696C6974794368616E676528722C2073686F77293B207D0A202020207D293B0A20202020746869732E697465';
wwv_flow_imp.g_varchar2_table(80) := '6D732E666F72456163682866756E6374696F6E20286C692C206E29207B0A2020202020206C692E636C6173734C6973742E746F67676C65282769732D646F6E65272C206E203C2069293B0A2020202020206C692E636C6173734C6973742E746F67676C65';
wwv_flow_imp.g_varchar2_table(81) := '282769732D616374697665272C206E203D3D3D2069293B0A2020202020207661722062203D206C692E66697273744368696C643B0A202020202020696620286E203D3D3D206929207B20622E7365744174747269627574652827617269612D6375727265';
wwv_flow_imp.g_varchar2_table(82) := '6E74272C20277374657027293B207D20656C7365207B20622E72656D6F76654174747269627574652827617269612D63757272656E7427293B207D0A202020202020622E7365744174747269627574652827617269612D6C6162656C272C202753746570';
wwv_flow_imp.g_varchar2_table(83) := '2027202B20286E202B203129202B2027206F662027202B20746F74616C202B20273A2027202B0A20202020202020206C692E717565727953656C6563746F7228272E6170772D6C6162656C27292E74657874436F6E74656E74202B20286E203C2069203F';
wwv_flow_imp.g_varchar2_table(84) := '20272C20636F6D706C6574656427203A20272729293B0A202020207D293B0A20202020746869732E7072657642746E2E64697361626C6564203D2069203D3D3D2030207C7C20746869732E6C6F636B732E70726576696F75733B0A20202020746869732E';
wwv_flow_imp.g_varchar2_table(85) := '6E65787442746E2E64697361626C6564203D2069203D3D3D20746F74616C202D2031207C7C20746869732E6C6F636B732E6E6578743B0A2020202076617220616374697665203D20746869732E6974656D735B695D2C2073203D20746869732E7363726F';
wwv_flow_imp.g_varchar2_table(86) := '6C6C65723B0A20202020732E7363726F6C6C4C656674203D206163746976652E6F66667365744C656674202D2028732E636C69656E745769647468202D206163746976652E6F6666736574576964746829202F20323B0A2020202069662028616E6E6F75';
wwv_flow_imp.g_varchar2_table(87) := '6E636529207B20746869732E6C6976652E74657874436F6E74656E74203D2027537465702027202B202869202B203129202B2027206F662027202B20746F74616C202B20273A2027202B20746869732E73746570735B695D2E6C6162656C3B207D0A2020';
wwv_flow_imp.g_varchar2_table(88) := '7D3B0A0A202057697A6172642E70726F746F747970652E6974656D7356616C6964203D2066756E6374696F6E2028726567696F6E29207B0A20202020766172206572726F7273203D205B5D3B0A20202020726567696F6E2E717565727953656C6563746F';
wwv_flow_imp.g_varchar2_table(89) := '72416C6C28275B69645D27292E666F72456163682866756E6374696F6E20286E29207B0A20202020202069662028212F5E505C642B5F2F2E74657374286E2E696429207C7C206E2E74797065203D3D3D202768696464656E2729207B2072657475726E3B';
wwv_flow_imp.g_varchar2_table(90) := '207D0A202020202020766172206974656D203D20617065782E6974656D286E2E6964293B0A202020202020696620286974656D2E67657456616C696469747920262620216974656D2E67657456616C696469747928292E76616C696429207B0A20202020';
wwv_flow_imp.g_varchar2_table(91) := '202020206572726F72732E70757368287B20747970653A20276572726F72272C206C6F636174696F6E3A2027696E6C696E65272C20706167654974656D3A206E2E69642C0A202020202020202020206D6573736167653A206974656D2E67657456616C69';
wwv_flow_imp.g_varchar2_table(92) := '646174696F6E4D65737361676528292C20756E736166653A2074727565207D293B0A2020202020207D0A202020207D293B0A20202020617065782E6D6573736167652E636C6561724572726F727328293B0A20202020696620286572726F72732E6C656E';
wwv_flow_imp.g_varchar2_table(93) := '67746829207B20617065782E6D6573736167652E73686F774572726F7273286572726F7273293B207D0A2020202072657475726E20216572726F72732E6C656E6774683B0A20207D3B0A0A202057697A6172642E70726F746F747970652E63616E4C6561';
wwv_flow_imp.g_varchar2_table(94) := '7665203D206173796E632066756E6374696F6E202866726F6D29207B0A2020202076617220726567696F6E203D20746869732E726567696F6E7328295B66726F6D5D3B0A2020202069662028746869732E6366672E76616C69646174654974656D732026';
wwv_flow_imp.g_varchar2_table(95) := '262021746869732E6974656D7356616C696428726567696F6E2929207B2072657475726E2066616C73653B207D0A2020202076617220666E203D20746869732E76616C696461746F72207C7C2028746869732E6366672E63616C6C6261636B207C7C2027';
wwv_flow_imp.g_varchar2_table(96) := '27292E73706C697428272E27292E7265647563652866756E6374696F6E20286F2C206B29207B0A20202020202072657475726E206F203F206F5B6B5D203A20756E646566696E65643B0A202020207D2C2077696E646F77293B0A20202020696620287479';
wwv_flow_imp.g_varchar2_table(97) := '70656F6620666E20213D3D202766756E6374696F6E2729207B2072657475726E20747275653B207D0A20202020747279207B0A20202020202072657475726E2028617761697420666E2866726F6D202B20312C2066726F6D202B20322C207B2072656769';
wwv_flow_imp.g_varchar2_table(98) := '6F6E49643A20746869732E69642C2073746174696349643A20746869732E73746570735B66726F6D5D2E7374617469634964207D292920213D3D2066616C73653B0A202020207D206361746368202865727229207B0A202020202020617065782E646562';
wwv_flow_imp.g_varchar2_table(99) := '75672E6572726F722827506167652057697A6172643A2076616C69646174696F6E2063616C6C6261636B206661696C6564272C20657272293B0A20202020202072657475726E2066616C73653B0A202020207D0A20207D3B0A0A20202F2F204576657279';
wwv_flow_imp.g_varchar2_table(100) := '206E617669676174696F6E207061746820656E647320686572652E20466F7277617264206A756D70732076616C696461746520656163682073746570207061737365642E0A202057697A6172642E70726F746F747970652E676F546F53746570203D2061';
wwv_flow_imp.g_varchar2_table(101) := '73796E632066756E6374696F6E20287374657029207B0A2020202076617220746172676574203D204E756D626572287374657029202D20313B0A2020202069662028746869732E62757379207C7C20214E756D6265722E6973496E746567657228746172';
wwv_flow_imp.g_varchar2_table(102) := '67657429207C7C20746172676574203C2030207C7C20746172676574203E3D20746869732E73746570732E6C656E677468207C7C20746172676574203D3D3D20746869732E696E64657829207B0A20202020202072657475726E2066616C73653B0A2020';
wwv_flow_imp.g_varchar2_table(103) := '20207D0A2020202069662028746172676574203E20746869732E696E64657820262620746869732E6C6F636B732E6E65787429207B2072657475726E2066616C73653B207D0A2020202069662028746172676574203C20746869732E696E646578202626';
wwv_flow_imp.g_varchar2_table(104) := '20746869732E6C6F636B732E70726576696F757329207B2072657475726E2066616C73653B207D0A20202020746869732E62757379203D20747275653B0A20202020766172207374617274203D20746869732E696E6465782C206174203D207374617274';
wwv_flow_imp.g_varchar2_table(105) := '3B0A20202020747279207B0A2020202020207768696C6520286174203C2074617267657429207B0A202020202020202069662028617420213D3D20746869732E696E64657829207B20746869732E696E646578203D2061743B20746869732E6170706C79';
wwv_flow_imp.g_varchar2_table(106) := '2866616C7365293B207D0A2020202020202020696620282128617761697420746869732E63616E4C65617665286174292929207B20627265616B3B207D0A202020202020202061742B2B3B0A2020202020207D0A20202020202069662028746172676574';
wwv_flow_imp.g_varchar2_table(107) := '203C20617429207B206174203D207461726765743B207D0A202020202020746869732E696E646578203D2061743B0A202020202020746869732E6170706C792874727565293B0A202020207D2066696E616C6C79207B0A202020202020746869732E6275';
wwv_flow_imp.g_varchar2_table(108) := '7379203D2066616C73653B0A202020207D0A2020202069662028617420213D3D20737461727429207B0A202020202020617065782E6576656E742E7472696767657228746869732E726F6F742C20277061676577697A6172646368616E6765272C207B20';
wwv_flow_imp.g_varchar2_table(109) := '70726576696F7573537465703A207374617274202B20312C2063757272656E74537465703A206174202B2031207D293B0A202020207D0A2020202072657475726E206174203D3D3D207461726765743B0A20207D3B0A202057697A6172642E70726F746F';
wwv_flow_imp.g_varchar2_table(110) := '747970652E6E657874203D2066756E6374696F6E202829207B2072657475726E20746869732E676F546F5374657028746869732E696E646578202B2032293B207D3B0A202057697A6172642E70726F746F747970652E70726576696F7573203D2066756E';
wwv_flow_imp.g_varchar2_table(111) := '6374696F6E202829207B2072657475726E20746869732E676F546F5374657028746869732E696E646578293B207D3B0A202057697A6172642E70726F746F747970652E67657443757272656E7453746570203D2066756E6374696F6E202829207B207265';
wwv_flow_imp.g_varchar2_table(112) := '7475726E20746869732E696E646578202B20313B207D3B0A202057697A6172642E70726F746F747970652E676574546F74616C5374657073203D2066756E6374696F6E202829207B2072657475726E20746869732E73746570732E6C656E6774683B207D';
wwv_flow_imp.g_varchar2_table(113) := '3B0A202057697A6172642E70726F746F747970652E72656672657368203D2066756E6374696F6E202829207B20746869732E6170706C792866616C7365293B207D3B0A202057697A6172642E70726F746F747970652E656E61626C654E657874203D2066';
wwv_flow_imp.g_varchar2_table(114) := '756E6374696F6E202829207B20746869732E6C6F636B732E6E657874203D2066616C73653B20746869732E6170706C792866616C7365293B207D3B0A202057697A6172642E70726F746F747970652E64697361626C654E657874203D2066756E6374696F';
wwv_flow_imp.g_varchar2_table(115) := '6E202829207B20746869732E6C6F636B732E6E657874203D20747275653B20746869732E6170706C792866616C7365293B207D3B0A202057697A6172642E70726F746F747970652E656E61626C6550726576696F7573203D2066756E6374696F6E202829';
wwv_flow_imp.g_varchar2_table(116) := '207B20746869732E6C6F636B732E70726576696F7573203D2066616C73653B20746869732E6170706C792866616C7365293B207D3B0A202057697A6172642E70726F746F747970652E64697361626C6550726576696F7573203D2066756E6374696F6E20';
wwv_flow_imp.g_varchar2_table(117) := '2829207B20746869732E6C6F636B732E70726576696F7573203D20747275653B20746869732E6170706C792866616C7365293B207D3B0A202057697A6172642E70726F746F747970652E73657456616C696461746F72203D2066756E6374696F6E202866';
wwv_flow_imp.g_varchar2_table(118) := '6E29207B20746869732E76616C696461746F72203D20666E3B207D3B0A0A202057697A6172642E70726F746F747970652E64657374726F79203D2066756E6374696F6E202829207B0A2020202069662028746869732E6F6273657276657229207B207468';
wwv_flow_imp.g_varchar2_table(119) := '69732E6F627365727665722E646973636F6E6E65637428293B207D0A20202020746869732E726F6F742E72656D6F76654576656E744C697374656E65722827636C69636B272C20746869732E6F6E436C69636B293B0A20202020746869732E726F6F742E';
wwv_flow_imp.g_varchar2_table(120) := '74657874436F6E74656E74203D2027273B0A2020202069662028746869732E666F6F74657229207B20746869732E666F6F7465722E72656D6F766528293B207D0A20202020746869732E726567696F6E7328292E666F72456163682866756E6374696F6E';
wwv_flow_imp.g_varchar2_table(121) := '20287229207B20696620287229207B20722E636C6173734C6973742E72656D6F766528276170772D68696464656E272C20276170772D656E74657227293B207D207D293B0A2020202069662028746869732E6C61796F757429207B0A2020202020207468';
wwv_flow_imp.g_varchar2_table(122) := '69732E6D6F7665642E666F72456163682866756E6374696F6E20286D29207B206D5B305D2E7265706C61636557697468286D5B315D293B207D293B0A202020202020746869732E6C61796F75742E72656D6F766528293B0A202020207D0A20202020696E';
wwv_flow_imp.g_varchar2_table(123) := '7374616E6365732E64656C65746528746869732E6964293B0A202020206966202821696E7374616E6365732E73697A65202626206B657973426F756E6429207B0A202020202020646F63756D656E742E72656D6F76654576656E744C697374656E657228';
wwv_flow_imp.g_varchar2_table(124) := '276B6579646F776E272C206F6E4B6579293B0A2020202020206B657973426F756E64203D2066616C73653B0A202020207D0A20207D3B0A0A202066756E6374696F6E206F6E4B6579286529207B0A202020206966202821652E616C744B6579207C7C2021';
wwv_flow_imp.g_varchar2_table(125) := '652E73686966744B6579207C7C20652E6374726C4B6579207C7C20652E6D6574614B6579207C7C20652E72657065617429207B2072657475726E3B207D0A2020202069662028652E6B657920213D3D20274172726F7752696768742720262620652E6B65';
wwv_flow_imp.g_varchar2_table(126) := '7920213D3D20274172726F774C6566742729207B2072657475726E3B207D0A202020207661722074203D20652E7461726765743B0A2020202069662028742E6973436F6E74656E744564697461626C65207C7C20742E636C6F736573742827696E707574';
wwv_flow_imp.g_varchar2_table(127) := '2C74657874617265612C73656C6563742C5B726F6C653D2274657874626F78225D2C5B726F6C653D22636F6D626F626F78225D2C5B726F6C653D2267726964225D2C5B726F6C653D22736C69646572225D2C5B726F6C653D226D656E75225D272929207B';
wwv_flow_imp.g_varchar2_table(128) := '2072657475726E3B207D0A2020202069662028646F63756D656E742E717565727953656C6563746F7228272E75692D7769646765742D6F7665726C6179272929207B2072657475726E3B207D202F2F206469616C6F67206F70656E0A2020202076617220';
wwv_flow_imp.g_varchar2_table(129) := '616C6C203D2041727261792E66726F6D28696E7374616E6365732E76616C7565732829293B0A202020202F2F207468652077697A61726420686F6C64696E6720666F6375732077696E733B206F746865727769736520746865206669727374206F6E6520';
wwv_flow_imp.g_varchar2_table(130) := '6F6E2074686520706167650A202020207661722077203D20616C6C2E66696E642866756E6374696F6E20287829207B0A20202020202072657475726E20782E726F6F742E636F6E7461696E73287429207C7C2028782E666F6F74657220262620782E666F';
wwv_flow_imp.g_varchar2_table(131) := '6F7465722E636F6E7461696E7328742929207C7C0A2020202020202020782E726567696F6E7328292E736F6D652866756E6374696F6E20287229207B2072657475726E207220262620722E636F6E7461696E732874293B207D293B0A202020207D29207C';
wwv_flow_imp.g_varchar2_table(132) := '7C20616C6C5B305D3B0A20202020652E70726576656E7444656661756C7428293B0A2020202069662028652E6B6579203D3D3D20274172726F7752696768742729207B20772E6E65787428293B207D20656C7365207B20772E70726576696F757328293B';
wwv_flow_imp.g_varchar2_table(133) := '207D0A20207D0A0A202066756E6374696F6E20696E7374616E636528696429207B0A2020202072657475726E206964203F20696E7374616E6365732E67657428696429203A20696E7374616E6365732E76616C75657328292E6E65787428292E76616C75';
wwv_flow_imp.g_varchar2_table(134) := '653B0A20207D0A0A202076617220617069203D207B0A20202020696E69743A2066756E6374696F6E202863666729207B0A20202020202069662028696E7374616E6365732E686173286366672E726567696F6E49642929207B20696E7374616E6365732E';
wwv_flow_imp.g_varchar2_table(135) := '676574286366672E726567696F6E4964292E64657374726F7928293B207D0A2020202020207661722077203D206E65772057697A61726428636667293B0A2020202020206966202821772E726F6F74207C7C2021772E6D6F756E74282929207B20726574';
wwv_flow_imp.g_varchar2_table(136) := '75726E3B207D0A202020202020696E7374616E6365732E73657428772E69642C2077293B0A20202020202069662028216B657973426F756E6429207B0A2020202020202020646F63756D656E742E6164644576656E744C697374656E657228276B657964';
wwv_flow_imp.g_varchar2_table(137) := '6F776E272C206F6E4B6579293B0A20202020202020206B657973426F756E64203D20747275653B0A2020202020207D0A202020207D2C0A20202020696E7374616E63653A20696E7374616E63652C0A20202020676F546F537465703A2066756E6374696F';
wwv_flow_imp.g_varchar2_table(138) := '6E2028737465702C20696429207B207661722077203D20696E7374616E6365286964293B2072657475726E2077203F20772E676F546F53746570287374657029203A2050726F6D6973652E7265736F6C76652866616C7365293B207D0A20207D3B0A2020';
wwv_flow_imp.g_varchar2_table(139) := '5B276E657874272C202770726576696F7573272C202767657443757272656E7453746570272C2027676574546F74616C5374657073272C202772656672657368272C2027656E61626C654E657874272C202764697361626C654E657874272C0A20202020';
wwv_flow_imp.g_varchar2_table(140) := '27656E61626C6550726576696F7573272C202764697361626C6550726576696F7573272C202764657374726F79275D2E666F72456163682866756E6374696F6E20286E616D6529207B0A202020206170695B6E616D655D203D2066756E6374696F6E2028';
wwv_flow_imp.g_varchar2_table(141) := '696429207B207661722077203D20696E7374616E6365286964293B2072657475726E2077203F20775B6E616D655D2829203A20756E646566696E65643B207D3B0A20207D293B0A20206170692E73657456616C696461746F72203D2066756E6374696F6E';
wwv_flow_imp.g_varchar2_table(142) := '2028666E2C20696429207B207661722077203D20696E7374616E6365286964293B20696620287729207B20772E73657456616C696461746F7228666E293B207D207D3B0A2020617065782E7061676557697A617264203D206170693B0A7D292877696E64';
wwv_flow_imp.g_varchar2_table(143) := '6F772E61706578293B0A';
end;
/
begin
wwv_flow_imp_shared.create_plugin_file(
 p_id=>wwv_flow_imp.id(7310000000000502)
,p_plugin_id=>wwv_flow_imp.id(7310000000000001)
,p_file_name=>'page-wizard.js'
,p_mime_type=>'text/javascript'
,p_file_charset=>'utf-8'
,p_file_content=>wwv_flow_imp.varchar2_to_blob(wwv_flow_imp.g_varchar2_table)
);
end;
/
begin
wwv_flow_imp.g_varchar2_table := wwv_flow_imp.empty_varchar2_table;
wwv_flow_imp.g_varchar2_table(1) := '2E617077207B0A20202D2D6170772D7072696D6172793A20766172282D2D75742D70616C657474652D7072696D6172792C20766172282D2D612D70616C657474652D7072696D6172792C202330623734366229293B0A20202D2D6170772D737563636573';
wwv_flow_imp.g_varchar2_table(2) := '733A20766172282D2D75742D70616C657474652D737563636573732C20766172282D2D612D70616C657474652D737563636573732C202332653764333229293B0A20202D2D6170772D7570636F6D696E673A20766172282D2D75742D636F6D706F6E656E';
wwv_flow_imp.g_varchar2_table(3) := '742D746578742D6D757465642D636F6C6F722C2023363637353861293B0A20202D2D6170772D6C696E653A20766172282D2D75742D636F6D706F6E656E742D626F726465722D636F6C6F722C2023636264356531293B0A20202D2D6170772D746578743A';
wwv_flow_imp.g_varchar2_table(4) := '20766172282D2D75742D636F6D706F6E656E742D746578742D6D757465642D636F6C6F722C2023356236623830293B0A20202D2D6170772D6163746976652D746578743A20766172282D2D6170772D7072696D617279293B0A20202D2D6170772D737572';
wwv_flow_imp.g_varchar2_table(5) := '666163653A20766172282D2D75742D636F6D706F6E656E742D6261636B67726F756E642D636F6C6F722C2023666666293B0A20202D2D6170772D62746E2D746578743A20766172282D2D75742D70616C657474652D7072696D6172792D636F6E74726173';
wwv_flow_imp.g_varchar2_table(6) := '742C2023666666293B0A20202D2D6170772D707265763A20766172282D2D6170772D7072696D617279293B0A20202D2D6170772D6E6578743A20766172282D2D6170772D7072696D617279293B0A20202D2D6170772D73697A653A20322E373572656D3B';
wwv_flow_imp.g_varchar2_table(7) := '0A20202D2D6170772D666F6E743A202E38373572656D3B0A20202D2D6170772D73706163696E673A203672656D3B0A20202D2D6170772D7261646975733A203870783B0A2020636F6E7461696E65722D747970653A20696E6C696E652D73697A653B0A20';
wwv_flow_imp.g_varchar2_table(8) := '2070616464696E673A203172656D20303B0A7D0A2E6170772D626172207B20646973706C61793A20677269643B20677269642D74656D706C6174652D636F6C756D6E733A206D696E6D617828302C20316672293B20616C69676E2D6974656D733A206365';
wwv_flow_imp.g_varchar2_table(9) := '6E7465723B206761703A202E373572656D3B207D0A2E6170772D2D7369646573202E6170772D626172207B20677269642D74656D706C6174652D636F6C756D6E733A206175746F206D696E6D617828302C2031667229206175746F3B207D0A2E6170772D';
wwv_flow_imp.g_varchar2_table(10) := '6E6176207B206F766572666C6F772D783A206175746F3B2070616464696E673A202E3572656D20303B20706F736974696F6E3A2072656C61746976653B207D0A2E617077202E6170772D7374657073207B20646973706C61793A20666C65783B206C6973';
wwv_flow_imp.g_varchar2_table(11) := '742D7374796C653A206E6F6E653B206D617267696E3A20303B2070616464696E673A20303B207D0A2E617077202E6170772D73746570207B20666C65783A2031203020766172282D2D6170772D73706163696E67293B20706F736974696F6E3A2072656C';
wwv_flow_imp.g_varchar2_table(12) := '61746976653B206D617267696E3A20303B20746578742D616C69676E3A2063656E7465723B207D0A2E6170772D737465703A3A6265666F72652C202E6170772D737465703A3A6166746572207B0A2020636F6E74656E743A2022223B20706F736974696F';
wwv_flow_imp.g_varchar2_table(13) := '6E3A206162736F6C7574653B20746F703A2063616C6328766172282D2D6170772D73697A6529202F2032202D20337078293B206865696768743A203670783B0A20206C6566743A2063616C63282D353025202B20766172282D2D6170772D73697A652920';
wwv_flow_imp.g_varchar2_table(14) := '2F2032293B2072696768743A2063616C6328353025202B20766172282D2D6170772D73697A6529202F2032293B0A7D0A2E6170772D737465703A3A6265666F7265207B206261636B67726F756E643A20766172282D2D6170772D6C696E65293B207D0A2E';
wwv_flow_imp.g_varchar2_table(15) := '6170772D737465703A3A6166746572207B206261636B67726F756E643A20766172282D2D6170772D73756363657373293B207472616E73666F726D3A207363616C65582830293B207472616E73666F726D2D6F726967696E3A206C6566743B207472616E';
wwv_flow_imp.g_varchar2_table(16) := '736974696F6E3A207472616E73666F726D202E347320656173653B207D0A2E6170772D737465703A66697273742D6368696C643A3A6265666F72652C202E6170772D737465703A66697273742D6368696C643A3A6166746572207B20646973706C61793A';
wwv_flow_imp.g_varchar2_table(17) := '206E6F6E653B207D0A2E6170772D737465702E69732D646F6E653A3A61667465722C202E6170772D737465702E69732D6163746976653A3A6166746572207B207472616E73666F726D3A207363616C65582831293B207D0A2E6170772D74726967676572';
wwv_flow_imp.g_varchar2_table(18) := '207B20646973706C61793A20666C65783B20666C65782D646972656374696F6E3A20636F6C756D6E3B20616C69676E2D6974656D733A2063656E7465723B206761703A202E3572656D3B2077696474683A20313030253B20626F726465723A20303B2062';
wwv_flow_imp.g_varchar2_table(19) := '61636B67726F756E643A206E6F6E653B2070616464696E673A2030202E323572656D3B20637572736F723A20706F696E7465723B20636F6C6F723A20766172282D2D6170772D74657874293B20666F6E743A20696E68657269743B20666F6E742D73697A';
wwv_flow_imp.g_varchar2_table(20) := '653A20766172282D2D6170772D666F6E74293B206C696E652D6865696768743A20312E343B207D0A2E6170772D646F74207B20706F736974696F6E3A2072656C61746976653B20646973706C61793A20677269643B20706C6163652D6974656D733A2063';
wwv_flow_imp.g_varchar2_table(21) := '656E7465723B2077696474683A20766172282D2D6170772D73697A65293B206865696768743A20766172282D2D6170772D73697A65293B20626F726465722D7261646975733A203530253B20626F726465723A2032707820736F6C696420766172282D2D';
wwv_flow_imp.g_varchar2_table(22) := '6170772D6C696E65293B206261636B67726F756E643A20766172282D2D6170772D73757266616365293B20636F6C6F723A20766172282D2D6170772D7570636F6D696E67293B20666F6E742D7765696768743A203730303B207A2D696E6465783A20313B';
wwv_flow_imp.g_varchar2_table(23) := '207472616E736974696F6E3A206261636B67726F756E642D636F6C6F72202E3235732C20626F726465722D636F6C6F72202E3235732C20636F6C6F72202E3235732C20626F782D736861646F77202E3235733B207D0A2E6170772D747269676765723A68';
wwv_flow_imp.g_varchar2_table(24) := '6F766572202E6170772D646F74207B20626F726465722D636F6C6F723A20766172282D2D6170772D7072696D617279293B207D0A2E6170772D636865636B207B20646973706C61793A206E6F6E653B207D0A2E69732D646F6E65202E6170772D646F7420';
wwv_flow_imp.g_varchar2_table(25) := '7B206261636B67726F756E643A20766172282D2D6170772D73756363657373293B20626F726465722D636F6C6F723A20766172282D2D6170772D73756363657373293B20636F6C6F723A20766172282D2D6170772D62746E2D74657874293B207D0A2E69';
wwv_flow_imp.g_varchar2_table(26) := '732D646F6E65202E6170772D636865636B207B20646973706C61793A20626C6F636B3B20616E696D6174696F6E3A206170772D706F70202E33357320656173652D6F75743B207D0A2E69732D646F6E65202E6170772D636865636B202B202A2C202E6973';
wwv_flow_imp.g_varchar2_table(27) := '2D646F6E65202E6170772D6E756D3A6E6F74283A6F6E6C792D6368696C6429207B20646973706C61793A206E6F6E653B207D0A2E69732D616374697665202E6170772D646F74207B206261636B67726F756E643A20766172282D2D6170772D7072696D61';
wwv_flow_imp.g_varchar2_table(28) := '7279293B20626F726465722D636F6C6F723A20766172282D2D6170772D7072696D617279293B20636F6C6F723A20766172282D2D6170772D62746E2D74657874293B20626F782D736861646F773A2030203020302035707820636F6C6F722D6D69782869';
wwv_flow_imp.g_varchar2_table(29) := '6E20737267622C20766172282D2D6170772D7072696D61727929203235252C207472616E73706172656E74293B207D0A2E69732D616374697665202E6170772D6C6162656C207B20636F6C6F723A20766172282D2D6170772D6163746976652D74657874';
wwv_flow_imp.g_varchar2_table(30) := '293B20666F6E742D7765696768743A203730303B207D0A2E6170772D62746E207B20646973706C61793A20696E6C696E652D666C65783B20616C69676E2D6974656D733A2063656E7465723B206A7573746966792D636F6E74656E743A2063656E746572';
wwv_flow_imp.g_varchar2_table(31) := '3B206761703A202E3472656D3B20626F726465723A20303B20626F726465722D7261646975733A20766172282D2D6170772D726164697573293B2070616464696E673A202E353572656D203172656D3B20666F6E743A20696E68657269743B20666F6E74';
wwv_flow_imp.g_varchar2_table(32) := '2D7765696768743A203630303B20636F6C6F723A20766172282D2D6170772D62746E2D74657874293B20637572736F723A20706F696E7465723B207472616E736974696F6E3A2066696C746572202E3135732C207472616E73666F726D202E3135733B20';
wwv_flow_imp.g_varchar2_table(33) := '7D0A2E6170772D62746E2D2D70726576696F7573207B206261636B67726F756E643A20766172282D2D6170772D70726576293B207D0A2E6170772D62746E2D2D6E657874207B206261636B67726F756E643A20766172282D2D6170772D6E657874293B20';
wwv_flow_imp.g_varchar2_table(34) := '7D0A2E6170772D62746E3A686F7665723A656E61626C6564207B2066696C7465723A206272696768746E65737328312E31293B207D0A2E6170772D62746E3A6163746976653A656E61626C6564207B207472616E73666F726D3A207472616E736C617465';
wwv_flow_imp.g_varchar2_table(35) := '5928317078293B207D0A2E6170772D62746E3A64697361626C6564207B206F7061636974793A202E343B20637572736F723A206E6F742D616C6C6F7765643B207D0A2E6170772D62746E3A666F6375732D76697369626C652C202E6170772D7472696767';
wwv_flow_imp.g_varchar2_table(36) := '65723A666F6375732D76697369626C65207B206F75746C696E653A2032707820736F6C696420766172282D2D6170772D7072696D617279293B206F75746C696E652D6F66667365743A203270783B207D0A2E6170772E6170772D666F6F746572207B2064';
wwv_flow_imp.g_varchar2_table(37) := '6973706C61793A20666C65783B206A7573746966792D636F6E74656E743A2073706163652D6265747765656E3B207D0A2E6170772D68696E7473207B20646973706C61793A20666C65783B20666C65782D777261703A20777261703B206A757374696679';
wwv_flow_imp.g_varchar2_table(38) := '2D636F6E74656E743A2063656E7465723B206761703A202E3572656D20312E373572656D3B206D617267696E3A202E3572656D203020303B20636F6C6F723A20766172282D2D6170772D74657874293B20666F6E742D73697A653A202E3831323572656D';
wwv_flow_imp.g_varchar2_table(39) := '3B207D0A2E6170772D68696E7473206B6264207B20626F726465723A2031707820736F6C696420766172282D2D6170772D6C696E65293B20626F726465722D7261646975733A203470783B2070616464696E673A202E3172656D202E3572656D3B206261';
wwv_flow_imp.g_varchar2_table(40) := '636B67726F756E643A20766172282D2D6170772D73757266616365293B207D0A2E6170772D7372207B20706F736974696F6E3A206162736F6C7574653B2077696474683A203170783B206865696768743A203170783B206F766572666C6F773A20686964';
wwv_flow_imp.g_varchar2_table(41) := '64656E3B20636C69702D706174683A20696E73657428353025293B2077686974652D73706163653A206E6F777261703B207D0A2E6170772E6170772D6572726F72207B2070616464696E673A203172656D3B20626F726465723A2032707820736F6C6964';
wwv_flow_imp.g_varchar2_table(42) := '20766172282D2D75742D70616C657474652D64616E6765722C2023633432363265293B207D0A2E6170772D68696464656E207B20646973706C61793A206E6F6E652021696D706F7274616E743B207D0A2E6170772D656E746572207B20616E696D617469';
wwv_flow_imp.g_varchar2_table(43) := '6F6E3A206170772D696E202E337320656173652D6F75743B207D0A406B65796672616D6573206170772D696E207B2066726F6D207B206F7061636974793A20303B207472616E73666F726D3A207472616E736C617465582831327078293B207D207D0A40';
wwv_flow_imp.g_varchar2_table(44) := '6B65796672616D6573206170772D706F70207B2066726F6D207B206F7061636974793A20303B207472616E73666F726D3A207363616C65282E33293B207D207D0A40636F6E7461696E657220286D61782D77696474683A20363430707829207B0A20202E';
wwv_flow_imp.g_varchar2_table(45) := '6170772D2D7369646573202E6170772D626172207B20677269642D74656D706C6174652D636F6C756D6E733A20316672203166723B207D0A20202E6170772D2D7369646573202E6170772D6E6176207B20677269642D636F6C756D6E3A2031202F202D31';
wwv_flow_imp.g_varchar2_table(46) := '3B20677269642D726F773A20313B207D0A20202E6170772D2D7369646573202E6170772D62746E2D2D70726576696F7573207B206A7573746966792D73656C663A2073746172743B207D0A20202E6170772D2D7369646573202E6170772D62746E2D2D6E';
wwv_flow_imp.g_varchar2_table(47) := '657874207B206A7573746966792D73656C663A20656E643B207D0A20202E617077202E6170772D73746570207B20666C65782D62617369733A20352E3572656D3B207D0A20202E6170773A6E6F74282E6170772D2D766572746963616C29202E6170772D';
wwv_flow_imp.g_varchar2_table(48) := '68696E7473207B20646973706C61793A206E6F6E653B207D0A7D0A2F2A20566572746963616C206F7269656E746174696F6E202A2F0A2E6170772D2D766572746963616C202E6170772D6261722C202E6170772D2D766572746963616C2E6170772D2D73';
wwv_flow_imp.g_varchar2_table(49) := '69646573202E6170772D626172207B20677269642D74656D706C6174652D636F6C756D6E733A20316672203166723B207D0A2E6170772D2D766572746963616C202E6170772D6E61762C202E6170772D2D766572746963616C2E6170772D2D7369646573';
wwv_flow_imp.g_varchar2_table(50) := '202E6170772D6E6176207B20677269642D636F6C756D6E3A2031202F202D313B20677269642D726F773A20313B206F766572666C6F773A2076697369626C653B207D0A2E6170772D2D766572746963616C202E6170772D7374657073207B20666C65782D';
wwv_flow_imp.g_varchar2_table(51) := '646972656374696F6E3A20636F6C756D6E3B206761703A20312E3572656D3B207D0A2E6170772E6170772D2D766572746963616C202E6170772D73746570207B20666C65783A206E6F6E653B20746578742D616C69676E3A2073746172743B207D0A2E61';
wwv_flow_imp.g_varchar2_table(52) := '70772D2D766572746963616C202E6170772D74726967676572207B20666C65782D646972656374696F6E3A20726F773B206761703A202E373572656D3B2070616464696E673A20303B20746578742D616C69676E3A2073746172743B207D0A2E6170772D';
wwv_flow_imp.g_varchar2_table(53) := '2D766572746963616C202E6170772D646F74207B20666C65783A206E6F6E653B207D0A2E6170772D2D766572746963616C202E6170772D737465703A3A6265666F72652C202E6170772D2D766572746963616C202E6170772D737465703A3A6166746572';
wwv_flow_imp.g_varchar2_table(54) := '207B20646973706C61793A20626C6F636B3B20746F703A20766172282D2D6170772D73697A65293B20626F74746F6D3A202D312E3572656D3B206C6566743A2063616C6328766172282D2D6170772D73697A6529202F2032202D20337078293B20726967';
wwv_flow_imp.g_varchar2_table(55) := '68743A206175746F3B2077696474683A203670783B206865696768743A206175746F3B207D0A2E6170772D2D766572746963616C202E6170772D737465703A6C6173742D6368696C643A3A6265666F72652C202E6170772D2D766572746963616C202E61';
wwv_flow_imp.g_varchar2_table(56) := '70772D737465703A6C6173742D6368696C643A3A6166746572207B20646973706C61793A206E6F6E653B207D0A2E6170772D2D766572746963616C202E6170772D737465703A3A6166746572207B207472616E73666F726D3A207363616C65592830293B';
wwv_flow_imp.g_varchar2_table(57) := '207472616E73666F726D2D6F726967696E3A20746F703B207D0A2E6170772D2D766572746963616C202E6170772D737465702E69732D646F6E653A3A6166746572207B207472616E73666F726D3A207363616C65592831293B207D0A2E6170772D2D7665';
wwv_flow_imp.g_varchar2_table(58) := '72746963616C202E6170772D737465702E69732D6163746976653A3A6166746572207B207472616E73666F726D3A207363616C65592830293B207D0A2E6170772D2D766572746963616C202E6170772D68696E7473207B206A7573746966792D636F6E74';
wwv_flow_imp.g_varchar2_table(59) := '656E743A20666C65782D73746172743B207D0A2F2A20566572746963616C20636F6E7461696E65722E205769647468206F6620746865207374657020636F6C756D6E3A202D2D6170772D73696465202A2F0A2E6170772D646F636B207B20646973706C61';
wwv_flow_imp.g_varchar2_table(60) := '793A20666C65783B20666C65783A2030203020313030253B2077696474683A20313030253B206D696E2D77696474683A20303B206D617267696E2D626F74746F6D3A203172656D3B20626F726465723A2031707820736F6C696420766172282D2D75742D';
wwv_flow_imp.g_varchar2_table(61) := '636F6D706F6E656E742D626F726465722D636F6C6F722C2023653065306530293B20626F726465722D7261646975733A203870783B206261636B67726F756E643A20766172282D2D75742D636F6D706F6E656E742D6261636B67726F756E642D636F6C6F';
wwv_flow_imp.g_varchar2_table(62) := '722C2023666666293B207D0A2E6170772D646F636B2D73696465207B20666C65783A2030203020766172282D2D6170772D736964652C20313772656D293B2070616464696E673A2030203172656D3B20626F726465722D696E6C696E652D656E643A2031';
wwv_flow_imp.g_varchar2_table(63) := '707820736F6C696420766172282D2D75742D636F6D706F6E656E742D626F726465722D636F6C6F722C2023653065306530293B207D0A2E6170772D646F636B2D70616E656C207B20666C65783A20313B206D696E2D77696474683A20303B207061646469';
wwv_flow_imp.g_varchar2_table(64) := '6E673A203172656D3B207D0A2E6170772D646F636B2D73696465203E202A2C202E6170772D646F636B2D70616E656C203E202A207B206D617267696E2D626F74746F6D3A20303B207D0A406D6564696120286D61782D77696474683A2037363870782920';
wwv_flow_imp.g_varchar2_table(65) := '7B0A20202E6170772D646F636B207B20666C65782D646972656374696F6E3A20636F6C756D6E3B207D0A20202E6170772D646F636B2D73696465207B20666C65782D62617369733A206175746F3B20626F726465722D696E6C696E652D656E643A20303B';
wwv_flow_imp.g_varchar2_table(66) := '20626F726465722D626F74746F6D3A2031707820736F6C696420766172282D2D75742D636F6D706F6E656E742D626F726465722D636F6C6F722C2023653065306530293B207D0A7D0A406D656469612028707265666572732D726564756365642D6D6F74';
wwv_flow_imp.g_varchar2_table(67) := '696F6E3A2072656475636529207B0A20202E617077202A2C202E617077202A3A3A6265666F72652C202E617077202A3A3A61667465722C202E6170772D656E7465722C202E6170772D636865636B207B20616E696D6174696F6E3A206E6F6E652021696D';
wwv_flow_imp.g_varchar2_table(68) := '706F7274616E743B207472616E736974696F6E3A206E6F6E652021696D706F7274616E743B207D0A7D0A';
end;
/
begin
wwv_flow_imp_shared.create_plugin_file(
 p_id=>wwv_flow_imp.id(7310000000000503)
,p_plugin_id=>wwv_flow_imp.id(7310000000000001)
,p_file_name=>'page-wizard.css'
,p_mime_type=>'text/css'
,p_file_charset=>'utf-8'
,p_file_content=>wwv_flow_imp.varchar2_to_blob(wwv_flow_imp.g_varchar2_table)
);
end;
/
begin
wwv_flow_imp.import_end(p_auto_install_sup_obj => nvl(wwv_flow_application_install.get_auto_install_sup_obj, false));
commit;
end;
/
set verify on feedback on define on
prompt  ...done
