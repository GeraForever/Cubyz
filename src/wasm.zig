const std = @import("std");
const builtin = @import("builtin");
const c = @import("c");

const main = @import("main");
const Side = main.sync.Side;

pub const Mod = struct {
    allocator: main.heap.NeverFailingAllocator,

    name: []const u8,
    store: *c.wasmtime_store_t,
    context: *c.wasmtime_context_t,
    instance: c.wasmtime_instance_t,
    memory_mode: MemoryMode,

    runtime: *Runtime,

    current_state_finished: bool = true,
    children: main.List(*Mod) = .empty,
    dependencies: main.List(*Mod) = .empty,

    visit_state: enum {
        unvisited,
        visiting,
        done,
    } = .unvisited,

    memory_ext: c.wasmtime_memory_t,

    alloc_fn: c.wasmtime_func_t,
    free_fn: c.wasmtime_func_t,

    fn isMemory64(module: ?*c.wasmtime_module_t) bool {
        var exports: c.wasm_exporttype_vec_t = undefined;
        c.wasmtime_module_exports(module, &exports);
        defer c.wasm_exporttype_vec_delete(&exports);

        for (exports.data[0..exports.size]) |exp| {
            const ty = c.wasm_exporttype_type(exp);
            if (c.wasm_externtype_kind(ty) == c.WASM_EXTERN_MEMORY) {
                const mem_ty = c.wasm_externtype_as_memorytype_const(ty);
                return c.wasmtime_memorytype_is64(mem_ty);
            }
        }
        return false;
    }

    pub fn init(allocator: main.heap.NeverFailingAllocator, runtime: *Runtime, name: []const u8, path: []const u8) !*Mod {
        const wasm_bytes = try main.files.cwd().read(main.stackAllocator, path);
        defer main.stackAllocator.free(wasm_bytes);

        const mod = allocator.create(Mod);
        errdefer allocator.destroy(mod);

        const store = c.wasmtime_store_new(runtime.engine, mod, null) orelse return error.WasmError;
        errdefer c.wasmtime_store_delete(store);
        const context = c.wasmtime_store_context(store) orelse return error.WasmError;

        const wasi_config: ?*c.wasi_config_t = c.wasi_config_new();
        c.wasi_config_inherit_stdout(wasi_config);
        c.wasi_config_inherit_stderr(wasi_config);
        try wrapError(c.wasmtime_context_set_wasi(context, wasi_config), null);

        var module: ?*c.wasmtime_module_t = null;
        try wrapError(c.wasmtime_module_new(runtime.engine, wasm_bytes.ptr, wasm_bytes.len, &module), null);
        defer c.wasmtime_module_delete(module);

        const linker = if (isMemory64(module)) runtime.linker64 else runtime.linker32;

        var instance: c.wasmtime_instance_t = undefined;
        var trap: ?*c.wasm_trap_t = null;
        try wrapError(c.wasmtime_linker_instantiate(linker, context, module, &instance, &trap), trap);

        var mem_ext: c.wasmtime_extern_t = undefined;
        if (!c.wasmtime_instance_export_get(context, &instance, "memory".ptr, 6, &mem_ext) or mem_ext.kind != c.WASMTIME_EXTERN_MEMORY) {
            return error.MissingMemory;
        }

        const owned_name = allocator.dupe(u8, name);
        errdefer allocator.free(owned_name);

        mod.* = Mod{
            .allocator = allocator,
            .name = owned_name,
            .runtime = runtime,

            .store = store,
            .context = context,
            .instance = instance,

            .memory_ext = mem_ext.of.memory,
            .memory_mode = if (isMemory64(module)) .m64 else .m32,
            .alloc_fn = undefined,
            .free_fn = undefined,
        };

        if (mod.getExportedFunc("alloc")) |func| {
            mod.alloc_fn = func;
        } else {
            return error.MissingAlloc;
        }
        if (mod.getExportedFunc("free")) |func| {
            mod.free_fn = func;
        } else {
            return error.MissingFree;
        }
        if (mod.getExportedFunc("_initialize")) |func| {
            _ = try mod.call(&func, &.{}, &.{});
        }

        return mod;
    }

    pub fn deinit(self: *Mod) void {
        c.wasmtime_store_delete(self.store);
        self.allocator.free(self.name);
        self.children.deinit(self.allocator);
        self.dependencies.deinit(self.allocator);
    }

    pub fn getIndirectFunc(self: Mod, index: u64) ?c.wasmtime_func_t {
        var ext: c.wasmtime_extern_t = undefined;

        if (!c.wasmtime_instance_export_get(
            self.context,
            &self.instance,
            "__indirect_function_table".ptr,
            "__indirect_function_table".len,
            &ext,
        ) or ext.kind != c.WASMTIME_EXTERN_TABLE) {
            return null;
        }

        var val: c.wasmtime_val_t = undefined;

        if (!c.wasmtime_table_get(self.context, &ext.of.table, index, &val)) {
            return null;
        }

        defer c.wasmtime_val_unroot(&val);

        if (val.kind != c.WASMTIME_FUNCREF or val.of.funcref.store_id == 0) {
            return null;
        }

        return val.of.funcref;
    }

    pub fn getExportedFunc(self: Mod, name: []const u8) ?c.wasmtime_func_t {
        var ext: c.wasmtime_extern_t = undefined;
        if (!c.wasmtime_instance_export_get(self.context, &self.instance, name.ptr, name.len, &ext) or ext.kind != c.WASMTIME_EXTERN_FUNC) {
            return null;
        }

        return ext.of.func;
    }

    pub fn call(self: Mod, func: *const c.wasmtime_func_t, args: []const Val, comptime ret_typs: []const ValType) ![ret_typs.len]Val {
        var trap: ?*c.wasm_trap_t = null;

        const params = main.stackAllocator.alloc(c.wasmtime_val_t, args.len);
        defer main.stackAllocator.free(params);
        
        const results = main.stackAllocator.alloc(c.wasmtime_val_t, ret_typs.len);
        defer main.stackAllocator.free(results);

        for (args, params) |arg, *out| {
            out.* = arg.toVal(self.memory_mode);
        }

        try wrapError(c.wasmtime_func_call(self.context, func, params.ptr, params.len, results.ptr, results.len, &trap), trap);

        var rets: [ret_typs.len]Val = undefined;
        for (&rets, results, ret_typs) |*out, ret, return_typ| {
            out.* = Val.fromVal(return_typ, ret);
        }
        return rets;
    }

    pub fn memory(self: Mod) []u8 {
        const data_ptr = c.wasmtime_memory_data(self.context, &self.memory_ext);
        const data_size = c.wasmtime_memory_data_size(self.context, &self.memory_ext);
        return data_ptr[0..data_size];
    }

    pub fn readSlice(self: Mod, ptr: u64, len: u64) !?Allocation {
        const data_size = c.wasmtime_memory_data_size(self.context, &self.memory_ext);
        if (ptr > data_size or len > data_size - ptr) return error.IllegalMemory;
        if (ptr == 0) return null;
        return .{.ptr = ptr, .len = len};
    }

    pub const Allocation = struct {
        ptr: u64 = 0,
        len: u64 = 0,
    };

    pub fn alloc(self: Mod, len: u64) !Allocation {
        const res = try self.call(&self.alloc_fn, &.{.{.ptr = len}}, &.{.ptr});
        const ptr = res[0].ptr;
        if (ptr == 0) {
            return error.WasmOutOfMemory;
        }

        const data_size = c.wasmtime_memory_data_size(self.context, &self.memory_ext);
        if (ptr > data_size or len > data_size - ptr) {
            return error.IllegalMemory;
        }

        return .{.ptr = ptr, .len = len};
    }

    pub fn check(self: Mod, comptime T: type, ptr: u64) !Allocation {
        if (ptr == 0) {
            return error.WasmOutOfMemory;
        }

        const data_size = c.wasmtime_memory_data_size(self.context, &self.memory_ext);
        if (ptr > data_size or @sizeOf(T) > data_size - ptr) {
            return error.IllegalMemory;
        }

        return .{.ptr = ptr, .len = @sizeOf(T)};
    }

    pub fn free(self: Mod, allocation: Allocation) !void {
        _ = try self.call(&self.free_fn, &.{.{.ptr = allocation.ptr}, .{.ptr = allocation.len}}, &.{});
    }

    pub fn copy(self: Mod, allocation: Allocation, data: []const u8) void {
        @memcpy(self.raw(allocation), data);
    }

    pub fn set(self: Mod, comptime T: type, allocation: Allocation, data: T) void {
        std.debug.assert(allocation.len == @sizeOf(T));

        const Int = @Int(.unsigned, @bitSizeOf(T));
        const bits: Int = @bitCast(data);
        const bytes = std.mem.nativeToLittle(Int, bits);

        @memcpy(self.raw(allocation), std.mem.asBytes(&bytes));
    }

    pub fn raw(self: Mod, allocation: Allocation) []u8 {
        return self.memory()[allocation.ptr..allocation.ptr + allocation.len];
    }
};

const MemoryMode = enum {
    m32,
    m64,
};

pub const ValType = enum {
    i32,
    u32,
    i64,
    u64,
    f32,
    f64,
    externref,
    funcref,
    ptr,

    pub fn valtype(self: ValType, memory_mode: MemoryMode) ?*c.wasm_valtype_t {
        return switch (self) {
            .i32 => c.wasm_valtype_new_i32(),
            .u32 => c.wasm_valtype_new_i32(),
            .i64 => c.wasm_valtype_new_i64(),
            .u64 => c.wasm_valtype_new_i64(),
            .f32 => c.wasm_valtype_new_f32(),
            .f64 => c.wasm_valtype_new_f64(),
            .externref => c.wasm_valtype_new_externref(),
            .funcref => c.wasm_valtype_new_funcref(),
            .ptr => c.wasm_valtype_new(switch(memory_mode) {
                .m32 => c.WASM_I32,
                .m64 => c.WASM_I64,
            }),
        };
    }
};

pub const Val = union(ValType) {
    i32: i32,
    u32: u32,
    i64: i64,
    u64: u64,
    f32: f32,
    f64: f64,
    externref: c.wasmtime_externref_t,
    funcref: c.wasmtime_func_t,
    ptr: u64,

    pub fn fromVal(typ: ValType, val: c.wasmtime_val_t) Val {
        return switch (typ) {
            .i32 => .{ .i32 = val.of.i32 },
            .u32 => .{ .u32 = @bitCast(val.of.i32) },
            .i64 => .{ .i64 = val.of.i64 },
            .u64 => .{ .u64 = @bitCast(val.of.i64) },
            .f32 => .{ .f32 = val.of.f32 },
            .f64 => .{ .f64 = val.of.f64 },
            .externref => .{ .externref = val.of.externref },
            .funcref => .{ .funcref = val.of.funcref },
            .ptr => .{ .ptr = if (val.kind == c.WASM_I32) @intCast(val.of.i32) else @bitCast(val.of.i64) }
        };
    }

    pub fn toVal(self: Val, memory_mode: MemoryMode) c.wasmtime_val_t {
        return switch (self) {
            .i32 => |i| .{ .kind = c.WASM_I32, .of = .{ .i32 = i } },
            .u32 => |i| .{ .kind = c.WASM_I32, .of = .{ .i32 = @bitCast(i) } },
            .i64 => |i| .{ .kind = c.WASM_I64, .of = .{ .i64 = i } },
            .u64 => |i| .{ .kind = c.WASM_I64, .of = .{ .i64 = @bitCast(i) } },
            .f32 => |f| .{ .kind = c.WASM_F32, .of = .{ .f32 = f } },
            .f64 => |f| .{ .kind = c.WASM_F64, .of = .{ .f64 = f } },
            .externref => |ext| .{ .kind = c.WASM_EXTERNREF, .of = .{ .externref = ext } },
            .funcref => |func| .{ .kind = c.WASM_FUNCREF, .of = .{ .funcref = func } },
            .ptr => |p| switch (memory_mode) {
                .m32 => .{ .kind = c.WASM_I32, .of = .{ .i32 = @intCast(p) } },
                .m64 => .{ .kind = c.WASM_I64, .of = .{ .i64 = @bitCast(p) } },
            },
        };
    }
};

pub fn Callable(F: type) type {
    const R = @typeInfo(F).@"fn".return_type orelse @compileError("Callable does not support generic functions");

    return union(enum) {
        code: *const F,
        wasm: struct {
            exec: c.wasmtime_func_t,
            data: u64,
            mod: *Mod,
        },

        pub fn call(self: @This(), args: anytype) R {
            return @call(.auto, self.code, args);
        }

        pub fn callWasm(self: @This(), args: []const Val, comptime ret_typs: []const ValType) ![ret_typs.len]Val {
            const wasm_args = main.stackAllocator.alloc(Val, args.len + 1);
            defer main.stackAllocator.free(wasm_args);

            @memcpy(wasm_args[0..args.len], args);
            wasm_args[args.len] = .{ .ptr = self.wasm.data };
            return self.wasm.mod.call(&self.wasm.exec, wasm_args, ret_typs);
        }
    };
}

const Callback = fn(env: ?*anyopaque, mod: *Mod, args: []const Val, ret: []Val) ?*c.wasm_trap_t;

pub const FuncDecl = struct {
    args: []const ValType,
    rets: []const ValType,
    name: []const u8,
    func: Callback,
    side: Side,
};

pub const Runtime = struct {
    allocator: main.heap.NeverFailingAllocator,
    engine: *c.wasm_engine_t,
    linker32: ?*c.wasmtime_linker_t,
    linker64: ?*c.wasmtime_linker_t,
    mods: main.List(*Mod),

    pub fn init(allocator: main.heap.NeverFailingAllocator, comptime side: Side, comptime functions: []const FuncDecl) !Runtime {
        const engine = c.wasm_engine_new() orelse return error.WasmEngineError;
        errdefer c.wasm_engine_delete(engine);

        const linker32 = c.wasmtime_linker_new(engine);
        errdefer c.wasmtime_linker_delete(linker32);

        const linker64 = c.wasmtime_linker_new(engine);
        errdefer c.wasmtime_linker_delete(linker64);

        try wrapError(c.wasmtime_linker_define_wasi(linker32), null);
        try wrapError(c.wasmtime_linker_define_wasi(linker64), null);

        var runtime = Runtime{
            .allocator = allocator,
            .engine = engine,
            .linker32 = linker32,
            .linker64 = linker64,
            .mods = .empty,
        };
        errdefer runtime.deinit();

        inline for (functions) |func| {
            try runtime.defineFunc(func.args, func.rets, func.name, if (side == func.side) func.func else struct {
                fn callback(_: ?*anyopaque, _: *Mod, _: []const Val, _: []Val) ?*c.wasm_trap_t {
                    const msg = main.stackAllocator.print("{s}: must be called on {s}", .{func.name, @tagName(func.side)});
                    defer main.stackAllocator.free(msg);
                    return c.wasmtime_trap_new(msg.ptr, msg.len);
                }
            }.callback);
        }

        return runtime;
    }

    pub fn deinit(self: Runtime) void {
        for (self.mods.items) |mod| {
            mod.*.deinit();
            self.allocator.destroy(mod);
        }
        self.mods.deinit(self.allocator);
        c.wasmtime_linker_delete(self.linker32);
        c.wasmtime_linker_delete(self.linker64);
        c.wasm_engine_delete(self.engine);
    }

    pub fn findMod(self: Runtime, name: []const u8) ?*Mod {
        for (self.mods.items) |mod| {
            if (std.mem.eql(u8, mod.name, name)) {
                return mod;
            }
        }
        return null;
    }

    fn defineFunc(self: *Runtime, comptime args: []const ValType, comptime rets: []const ValType, comptime name: []const u8, comptime func: Callback) !void {
        try defineFuncMemoryMode(self.linker32, args, rets, name, func, .m32);
        try defineFuncMemoryMode(self.linker64, args, rets, name, func, .m64);
    }

    fn defineFuncMemoryMode(linker: ?*c.wasmtime_linker_t, comptime args: []const ValType, comptime rets: []const ValType, comptime name: []const u8, comptime func: Callback, comptime memory_mode: MemoryMode) !void {
        var params_vec: c.wasm_valtype_vec_t = undefined;
        var results_vec: c.wasm_valtype_vec_t = undefined;
        c.wasm_valtype_vec_new_uninitialized(&params_vec, args.len);
        defer c.wasm_valtype_vec_delete(&params_vec);
        c.wasm_valtype_vec_new_uninitialized(&results_vec, rets.len);
        defer c.wasm_valtype_vec_delete(&results_vec);

        for (args, params_vec.data[0..args.len]) |typ, *out| {
            out.* = typ.valtype(memory_mode);
        }
        for (rets, results_vec.data[0..rets.len]) |typ, *out| {
            out.* = typ.valtype(memory_mode);
        }

        const func_ty = c.wasm_functype_new(&params_vec, &results_vec);
        defer c.wasm_functype_delete(func_ty);
        try wrapError(c.wasmtime_linker_define_func(linker, "cubyz", 5, name.ptr, name.len, func_ty, struct {
            fn callback(env: ?*anyopaque, caller: ?*c.wasmtime_caller_t, params: [*c]const c.wasmtime_val_t, nparams: usize, results: [*c]c.wasmtime_val_t, nresults: usize) callconv(.c) ?*c.wasm_trap_t {
                const context = c.wasmtime_caller_context(caller);
                const data = c.wasmtime_context_get_data(context);
                const mod: *Mod = @ptrCast(@alignCast(data.?));

                const param_vals = main.stackAllocator.alloc(Val, nparams);
                defer main.stackAllocator.free(param_vals);
                for (params[0..nparams], param_vals, args) |val, *out, arg| {
                    out.* = Val.fromVal(arg, val);
                }
                const ret_vals = main.stackAllocator.alloc(Val, nresults);
                defer main.stackAllocator.free(ret_vals);
                defer for (results[0..nresults], ret_vals) |*out, val| {
                    out.* = val.toVal(memory_mode);
                };
                return func(env, mod, param_vals, ret_vals);
            }
        }.callback, null, null), null);
    }

    pub fn loadModStage(self: *Runtime, func_name: []const u8) !void {
        for (self.mods.items) |mod| {
            mod.current_state_finished = false;
            mod.children.clearRetainingCapacity();
            mod.dependencies.clearRetainingCapacity();
            mod.visit_state = .unvisited;
        }

        var queue: main.List(*Mod) = .empty;
        defer queue.deinit(self.allocator);

        const dest = queue.addMany(self.allocator, self.mods.items.len);
        var it = std.mem.reverseIterator(self.mods.items);
        var i: usize = 0;
        while (it.next()) |child| : (i += 1) {
            dest[i] = child;
        }

        while (queue.popOrNull()) |mod| {
            if (mod.getExportedFunc(func_name)) |*func| {
                _ = mod.call(func, &.{}, &.{}) catch |err| {
                    return err;
                };
            }
            mod.current_state_finished = true;

            const child_dest = queue.addMany(self.allocator, mod.children.items.len);
            var child_it = std.mem.reverseIterator(mod.children.items);
            var child_i: usize = 0;
            while (child_it.next()) |child| : (child_i += 1) {
                child_dest[child_i] = child;
            }
        }
    }

    pub fn loadMod(self: *Runtime, name: []const u8, path: []const u8) !void {
        const mod = try Mod.init(self.allocator, self, name, path);
        self.mods.append(self.allocator, mod);
    }
};

fn wrapError(err: ?*c.wasmtime_error_t, trap: ?*c.wasm_trap_t) !void {
    if (err) |e| {
        defer c.wasmtime_error_delete(err);

        var error_msg: c.wasm_byte_vec_t = undefined;
        c.wasmtime_error_message(e, &error_msg);
        defer c.wasm_byte_vec_delete(&error_msg);

        std.log.err("Wasm error: {s}\n", .{error_msg.data[0..error_msg.size]});

        if (trap == null) {
            return error.WasmError;
        }
    }

    if (trap) |t| {
        defer c.wasm_trap_delete(t);

        var trap_msg: c.wasm_byte_vec_t = undefined;
        c.wasm_trap_message(t, &trap_msg);
        defer c.wasm_byte_vec_delete(&trap_msg);

        std.log.err("Wasm trap: {s}\n", .{trap_msg.data[0..trap_msg.size]});

        return error.WasmTrap;
    }
}