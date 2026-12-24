; ============================================================================
; AVON Stage 1 Compiler (v0.0.5) — Intel x86-64 Assembly Source
; Entry module linking all compiler stages via %include.
; Produces native Windows x86-64 PE32+ av.exe importing ONLY kernel32.dll.
; Zero LLVM. Zero CRT. Zero external assembler/linker at .av compile time.
; ============================================================================

import kernel32.dll: GetCommandLineA, GetStdHandle, CreateFileA, GetFileSize, ReadFile, WriteFile, CloseHandle, VirtualAlloc, CreateProcessA, WaitForSingleObject, GetExitCodeProcess, DeleteFileA, ExitProcess

entry av_entry

%include "defs.inc"
%include "win32.asm"
%include "diag.asm"
%include "types.asm"
%include "lexer.asm"
%include "parser.asm"
%include "semantic.asm"
%include "ir.asm"
%include "optimizer.asm"
%include "codegen_x64.asm"
%include "intrinsics.asm"
%include "pe_writer.asm"
%include "main.asm"

section .bss
    align 16
    h_stdout:           resq 1
    h_stderr:           resq 1
    io_written:         resd 1
    io_read:            resd 1
    had_error:          resd 1
    flag_emit_tokens:   resd 1
    flag_emit_ast:      resd 1
    flag_emit_ir:       resd 1
    flag_has_out:       resd 1
    align 8
    ; Dynamic VirtualAlloc arena pointers
    ptr_src_buf:        resq 1
    src_cap:            resq 1
    ptr_tok_buf:        resq 1
    ptr_str_raw_buf:    resq 1
    ptr_ast_buf:        resq 1
    ptr_stmt_list_buf:  resq 1
    ptr_fn_buf:         resq 1
    ptr_param_buf:      resq 1
    ptr_call_arg_buf:   resq 1
    ptr_ir_arg_buf:     resq 1
    ptr_fn_code_offs:   resq 1
    ptr_sym_buf:        resq 1
    ptr_scope_buf:      resq 1
    ptr_ir_buf:         resq 1
    ptr_slot_to_pool:   resq 1
    ptr_pool_buf:       resq 1
    ptr_pool_meta_buf:  resq 1
    ptr_local_meta_buf: resq 1
    ptr_label_offs:     resq 1
    ptr_fixup_buf:      resq 1
    ptr_code_buf:       resq 1
    ptr_pe_buf:         resq 1

    ; Counts & compiler state
    src_len:            resq 1
    tok_count:          resq 1
    str_raw_len:        resq 1
    ast_count:          resq 1
    stmt_list_count:    resq 1
    stmt_tmp_sp:        resq 1
    fn_count:           resq 1
    param_count:        resq 1
    call_arg_count:     resq 1
    ir_arg_count:       resq 1
    cur_fn_id:          resd 1
    cur_fn_ret_ty:      resd 1
    cur_fn_local_cnt:   resd 1
    cur_fn_max_args:    resd 1
    mode_check_only:    resd 1
    mode_run_after:     resd 1
    sym_count:          resq 1
    active_sym_count:   resq 1
    scope_depth:        resd 1
    loop_depth:         resd 1
    local_count:        resq 1
    loop_break_lbls:    resd LOOP_STACK_CAP
    loop_cont_lbls:     resd LOOP_STACK_CAP
    stmt_tmp_buf:       resd 4096
    arg_tmp_buf:        resd 256
    arg_tmp_sp:         resq 1
    startup_info:       resb 104
    proc_info:          resb 24
    child_exit_code:    resd 1
    temp_count:         resq 1
    label_count:        resq 1
    ir_count:           resq 1
    slot_count:         resq 1
    pool_len:           resq 1
    pool_count:         resq 1
    opt_dedup_count:    resq 1
    opt_fold_count:     resq 1
    code_len:           resq 1
    fixup_count:        resq 1
    pe_len:             resq 1
    main_fn_idx:        resq 1
    main_fn_count:      resq 1
    argv_count:         resq 1
    frame_size:         resq 1
    rt_need_u64:        resd 1
    rt_need_i64:        resd 1
    rt_need_bool:       resd 1
    rt_need_char:       resd 1
    rt_need_trap_ovf:   resd 1
    rt_need_trap_div0:  resd 1
    rt_need_sys:        resd 1
    rt_need_arg_helper: resd 1
    intr_need:          resb 32
    intr_code_offs:     resd 32
    intr_arg_helper_off: resd 1
    idata_iat_base_off: resd 1
    idata_actual_size:  resd 1
    rt_off_u64:         resd 1
    rt_off_i64:         resd 1
    rt_off_bool:        resd 1
    rt_off_char:        resd 1
    rt_off_trap_ovf:    resd 1
    rt_off_trap_div0:   resd 1
    trap_ovf_pool_off:  resd 1
    trap_div0_pool_off: resd 1
    ptr_opt_is_const:   resq 1
    ptr_opt_const_val:  resq 1
    align 8
    argv_ptrs:          resq ARGV_MAX
    argv_buf:           resb ARGV_BUF_CAP
    in_path_ptr:        resq 1
    out_path_buf:       resb PATH_BUF_CAP
    num_tmp_buf:        resb 32
    caret_buf:          resb 256
