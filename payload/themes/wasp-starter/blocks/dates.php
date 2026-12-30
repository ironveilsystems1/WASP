<?php
/**
 * Two blocks that know what day it is (10.88): the next due dates, and today's
 * opening hours. Worked out on the server, so no script goes to visitors.
 * Loaded by the theme, and by mu-plugins/13-wasp-starter.php for every other theme.
 */
if (!defined('ABSPATH')) { exit; }

if (!function_exists('wasp_dates_register')) {
    /** "a | b | c" on each line -> rows of trimmed parts. At most 60 lines. */
    function wasp_dates_rows($text) {
        $rows = array();
        foreach (array_slice(preg_split('/\R/', (string) $text), 0, 60) as $line) {
            if (trim($line) !== '') { $rows[] = array_map('trim', explode('|', $line)); }
        }
        return $rows;
    }

    /** Now, in the site's time zone. The filter is for tests. */
    function wasp_dates_now() {
        return apply_filters('wasp_dates_now', current_datetime());
    }

    /** Federal holidays of a year, as Y-m-d; one on a weekend is kept on the Friday or Monday next to it. */
    function wasp_dates_holidays($y, DateTimeZone $tz) {
        $out = array();
        // New Year, Emancipation Day (Washington, D.C.), Juneteenth, Independence, Veterans, Christmas; next New Year
        foreach (array("$y-01-01", "$y-04-16", "$y-06-19", "$y-07-04", "$y-11-11", "$y-12-25", ($y + 1) . '-01-01') as $d) {
            $d = new DateTimeImmutable($d, $tz);
            $out[] = $d->modify(array(6 => '-1 day', 7 => '+1 day')[(int) $d->format('N')] ?? '+0 day')->format('Y-m-d');
        }
        foreach (array('third monday of january', 'third monday of february', 'last monday of may', 'first monday of september', 'second monday of october', 'fourth thursday of november') as $d) {
            $out[] = (new DateTimeImmutable("$d $y", $tz))->format('Y-m-d');
        }
        return $out;
    }

    /** The working day a federal tax date falls on (section 7503 of the tax code): no weekend, no holiday in Washington. */
    function wasp_dates_working_day(DateTimeImmutable $d) {
        for ($i = 0; $i < 10 && ((int) $d->format('N') > 5 || in_array($d->format('Y-m-d'), wasp_dates_holidays((int) $d->format('Y'), $d->getTimezone()), true)); $i++) {
            $d = $d->modify('+1 day');
        }
        return $d;
    }

    /** The next $n dates: array(DateTimeImmutable, what, who, days left). */
    function wasp_dates_next($text, $n, $shift, DateTimeImmutable $now) {
        $today = $now->setTime(0, 0); $out = array();
        foreach (wasp_dates_rows($text) as $r) {
            if (!preg_match('/^(\d{1,2})-(\d{1,2})$/', $r[0], $m)) { continue; }
            $year = (int) $today->format('Y');
            for ($y = $year - 1; $y <= $year + 1; $y++) {   // 31 December can move into January
                if (!checkdate((int) $m[1], (int) $m[2], $y)) { continue; }
                $d = $today->setDate($y, (int) $m[1], (int) $m[2]);
                if ($shift) { $d = wasp_dates_working_day($d); }
                if ($d < $today) { continue; }
                $out[] = array($d, str_replace(array('{year}', '{last}'), array($y, $y - 1), $r[1] ?? ''), $r[2] ?? '', (int) $today->diff($d)->days);
                break;
            }
        }
        usort($out, function ($a, $b) { return $a[0] <=> $b[0]; });
        return array_slice($out, 0, max(1, min(12, (int) $n)));
    }

    function wasp_next_date_render($a) {
        $list = wasp_dates_next($a['rows'] ?? '', $a['count'] ?? 4, !empty($a['workingDay']), wasp_dates_now());
        if (!$list) { return ''; }
        $o = '';
        foreach ($list as $x) {
            $left = $x[3] === 0 ? 'today' : ($x[3] === 1 ? 'tomorrow' : $x[3] . ' days left');
            $o .= sprintf('<li><time datetime="%s"><b>%s</b> <span>%s</span></time><p><strong>%s</strong>%s</p><p class="left">%s</p></li>',
                esc_attr($x[0]->format('Y-m-d')), esc_html(wp_date('M j', $x[0]->getTimestamp() + 43200)), esc_html(wp_date('l', $x[0]->getTimestamp() + 43200)),
                esc_html($x[1]), $x[2] === '' ? '' : ' <span>' . esc_html($x[2]) . '</span>', esc_html($left));
        }
        return '<div ' . get_block_wrapper_attributes(array('class' => 'due-dates')) . '><ol>' . $o . '</ol></div>';
    }

    function wasp_open_today_render($a) {
        $days = array(); $names = array('mon', 'tue', 'wed', 'thu', 'fri', 'sat', 'sun');
        foreach (wasp_dates_rows($a['hours'] ?? '') as $r) {
            $i = array_search(strtolower(substr($r[0], 0, 3)), $names, true);
            if ($i !== false && ($r[1] ?? '') !== '' && strcasecmp($r[1], 'closed') !== 0) { $days[$i + 1] = $r[1]; }
        }
        if (!$days) { return ''; }
        $now = wasp_dates_now(); $w = (int) $now->format('N');
        $name = function ($plus) use ($now) { return wp_date('l', $now->modify("+$plus day")->getTimestamp()); };
        if (isset($days[$w])) {
            $t = sprintf('<strong>Today, %s:</strong> %s', esc_html($name(0)), esc_html($days[$w]));
        } else {
            $p = 1; while (!isset($days[($w + $p - 1) % 7 + 1])) { $p++; }
            $t = sprintf('<strong>Closed today.</strong> Next: %s, %s', esc_html($p === 1 ? 'tomorrow' : $name($p)), esc_html($days[($w + $p - 1) % 7 + 1]));
        }
        return '<p ' . get_block_wrapper_attributes(array('class' => 'open-today')) . '>' . $t . '</p>';
    }

    function wasp_dates_register() {
        if (WP_Block_Type_Registry::get_instance()->is_registered('wasp/next-date')) { return; }
        $url = get_theme_root_uri('wasp-starter') . '/wasp-starter/blocks/';
        wp_register_script('wasp-dates-editor', $url . 'dates-editor.js',
            array('wp-blocks', 'wp-element', 'wp-block-editor', 'wp-components', 'wp-server-side-render'), '1.0', true);
        wp_register_style('wasp-dates', $url . 'dates.css', array(), '1.0');
        foreach (array('next-date' => 'wasp_next_date_render', 'open-today' => 'wasp_open_today_render') as $dir => $fn) {
            register_block_type(__DIR__ . '/' . $dir, array('render_callback' => $fn,
                'editor_script_handles' => array('wasp-dates-editor'), 'style_handles' => array('wasp-dates')));
        }
    }

    /**
     * Any block with the class "until-2026-12-31" is gone the day after, one with
     * "from-2026-11-24" comes on that day. So a year-end notice does not stand
     * there in March. People who can edit pages still find it in the editor.
     */
    add_filter('render_block', function ($html, $block) {
        $c = $block['attrs']['className'] ?? '';
        if (!is_string($c) || !preg_match_all('/(?:^|\s)(until|from)-(\d{4}-\d\d-\d\d)(?=\s|$)/', $c, $m, PREG_SET_ORDER)) { return $html; }
        $today = wasp_dates_now()->format('Y-m-d');
        foreach ($m as $x) {
            if ($x[1] === 'until' ? $today > $x[2] : $today < $x[2]) { return ''; }
        }
        return $html;
    }, 10, 2);
}
