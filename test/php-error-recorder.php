<?php
/*
 * php-error-recorder.php — records every PHP deprecation, warning and notice
 * to one file, and changes nothing else. (10.47)
 *
 * Loaded before every script with auto_prepend_file, from an ini file in the
 * PHP's own scan directory, so it also covers processes started with a
 * cleared environment (update.sh's candidate runs under env -i). The file it
 * writes is the ini value wasp_ci.error_log, read with get_cfg_var() for the
 * same reason. test-php-compat.sh --log checks it.
 *
 * Why not error_log= and error_reporting=-1: the tests read PHP's own error
 * output (the built-in web server's log, wp-cli's stderr) for lines the code
 * writes on purpose, and moving error_log took those away from them. This
 * handler returns false, so PHP then does exactly what it would have done.
 *
 * What it skips: errors silenced with @ (deliberate, such as a request that
 * is allowed to fail), and its own failures, which it never reports.
 */
if (!function_exists('wasp_ci_record_error')) {
    function wasp_ci_record_error($no, $msg, $file = '', $line = 0) {
        // @ lowers error_reporting() to the fatal levels it already had (at
        // most 4437 in PHP 8); error_reporting(0) in the code lowers it to
        // none. Either way nothing below an error is left, and the code has
        // asked not to hear it.
        $fatal = E_ERROR | E_CORE_ERROR | E_COMPILE_ERROR | E_USER_ERROR | E_RECOVERABLE_ERROR | E_PARSE;
        if ((error_reporting() & ~$fatal) === 0) {
            return false;
        }
        $levels = array(
            E_DEPRECATED => 'Deprecated', E_USER_DEPRECATED => 'Deprecated',
            E_WARNING => 'Warning', E_USER_WARNING => 'Warning',
            E_CORE_WARNING => 'Warning', E_COMPILE_WARNING => 'Warning',
            E_NOTICE => 'Notice', E_USER_NOTICE => 'Notice',
        );
        $log = get_cfg_var('wasp_ci.error_log');
        if (isset($levels[$no]) && is_string($log) && $log !== '') {
            @file_put_contents($log, sprintf("[%s] PHP %s:  %s in %s on line %d\n",
                gmdate('d-M-Y H:i:s') . ' UTC', $levels[$no], $msg, $file, $line), FILE_APPEND | LOCK_EX);
        }
        return false;
    }
    set_error_handler('wasp_ci_record_error');
}
