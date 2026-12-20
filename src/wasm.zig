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

    current_state_finished: bool = true,
    children: main.List(*Mod) = .empty,
    dependencies: main.List(*Mod) = .empty,

    visit_state: enum {
        unvisited,
        visiting,
        done,
    } = .unvisited,

    manager: *ModManager,

    memory_ext: c.wasmtime_memory_t,

    alloc_fn: c.wasmtime_func_t,
    free_fn: c.wasmtime_func_t,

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

        std.debug.print(
            "Table index: {d}, val: {any}\n",
            .{ index, val },
        );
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

const ValType = enum {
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

const Val = union(ValType) {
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

const Callback = fn(env: ?*anyopaque, mod: *Mod, args: []const Val, ret: []Val) ?*c.wasm_trap_t;

pub const ModManager = struct {
    allocator: main.heap.NeverFailingAllocator,
    engine: *c.wasm_engine_t,
    linker32: ?*c.wasmtime_linker_t,
    linker64: ?*c.wasmtime_linker_t,
    mods: main.List(*Mod),
    side: Side,

    pub fn init(allocator: main.heap.NeverFailingAllocator, side: Side) !ModManager {
        const engine = c.wasm_engine_new() orelse return error.WasmEngineError;
        errdefer c.wasm_engine_delete(engine);

        const linker32 = c.wasmtime_linker_new(engine);
        errdefer c.wasmtime_linker_delete(linker32);

        const linker64 = c.wasmtime_linker_new(engine);
        errdefer c.wasmtime_linker_delete(linker64);

        try wrapError(c.wasmtime_linker_define_wasi(linker32), null);
        try wrapError(c.wasmtime_linker_define_wasi(linker64), null);

        var self = ModManager{
            .allocator = allocator,
            .engine = engine,
            .linker32 = linker32,
            .linker64 = linker64,
            .mods = .empty,
            .side = side,
        };
        try self.registerHostAPI();
        return self;
    }

    pub fn deinit(self: *ModManager) void {
        for (self.mods.items) |mod| {
            mod.*.deinit();
            self.allocator.destroy(mod);
        }
        self.mods.deinit(self.allocator);
        c.wasmtime_linker_delete(self.linker32);
        c.wasmtime_linker_delete(self.linker64);
        c.wasm_engine_delete(self.engine);
    }

    fn registerHostAPI(self: *ModManager) !void {
        try self.defineFunc(&.{.ptr, .ptr, .ptr, .ptr}, &.{}, .server, "load_asset", loadAssetCallback);
        try self.defineFunc(&.{.ptr, .ptr, .ptr, .ptr, .ptr, .ptr, .ptr, .ptr, .ptr, .ptr}, &.{}, .server, "register_command", registerCommandCallback);
        try self.defineFunc(&.{.ptr, .ptr}, &.{}, .server, "send_message", sendMessageCallback);
        try self.defineFunc(&.{.ptr, .ptr}, &.{.i32}, .server, "require_module", requireModuleCallback);
        try self.defineFunc(&.{.u32, .ptr, .ptr}, &.{.u32}, .server, "user_get_name", getUserNameCallback);

        try self.defineFunc(&.{.u32, .ptr, .ptr, .ptr}, &.{}, .server, "user_get_position", userGetPositionCallback);
        try self.defineFunc(&.{.u32, .f64, .f64, .f64}, &.{}, .server, "user_teleport", userTeleportCallback);
        try self.defineFunc(&.{.u32, .ptr, .ptr}, &.{}, .server, "user_send_message", userSendMessageCallback);

        try self.defineFunc(&.{.ptr, .ptr}, &.{}, .server, "server_log", serverLogCallback);
    }

    fn defineFunc(self: *ModManager, comptime args: []const ValType, comptime rets: []const ValType, comptime side: Side, comptime name: []const u8, comptime func: Callback) !void {
        try defineFuncMemoryMode(self.linker32, args, rets, side, name, func, .m32);
        try defineFuncMemoryMode(self.linker64, args, rets, side, name, func, .m64);
    }

    fn defineFuncMemoryMode(linker: ?*c.wasmtime_linker_t, comptime args: []const ValType, comptime rets: []const ValType, comptime side: Side, comptime name: []const u8, comptime func: Callback, comptime memory_mode: MemoryMode) !void {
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

                if (mod.manager.side != side) {
                    const msg = main.stackAllocator.printSentinel("{s}: this function is only available on the {s}", .{name, @tagName(side)}, 0);
                    defer main.stackAllocator.free(msg);

                    return c.wasmtime_trap_new(msg.ptr, msg.len);
                }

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

    pub fn findMod(self: *ModManager, name: []const u8) ?*Mod {
        for (self.mods.items) |mod| {
            if (std.mem.eql(u8, mod.name, name)) {
                return mod;
            }
        }
        return null;
    }

    pub fn loadMod(self: *ModManager, name: []const u8, path: []const u8) !void {
        const wasm_bytes = main.files.cwd().read(main.stackAllocator, path) catch {
            std.log.err("Missing Modding.wasm", .{});
            return;
        };
        defer main.stackAllocator.free(wasm_bytes);

        const mod = self.allocator.create(Mod);
        errdefer self.allocator.destroy(mod);

        const store = c.wasmtime_store_new(self.engine, mod, null) orelse return error.WasmError;
        errdefer c.wasmtime_store_delete(store);
        const context = c.wasmtime_store_context(store) orelse return error.WasmError;

        const wasi_config: ?*c.wasi_config_t = c.wasi_config_new();
        c.wasi_config_inherit_stdout(wasi_config);
        c.wasi_config_inherit_stderr(wasi_config);
        try wrapError(c.wasmtime_context_set_wasi(context, wasi_config), null);

        var module: ?*c.wasmtime_module_t = null;
        try wrapError(c.wasmtime_module_new(self.engine, wasm_bytes.ptr, wasm_bytes.len, &module), null);
        defer c.wasmtime_module_delete(module);

        const linker = if (isMemory64(module)) self.linker64 else self.linker32;

        var instance: c.wasmtime_instance_t = undefined;
        var trap: ?*c.wasm_trap_t = null;
        try wrapError(c.wasmtime_linker_instantiate(linker, context, module, &instance, &trap), trap);

        var mem_ext: c.wasmtime_extern_t = undefined;
        if (!c.wasmtime_instance_export_get(context, &instance, "memory".ptr, 6, &mem_ext) or mem_ext.kind != c.WASMTIME_EXTERN_MEMORY) {
            return error.MissingMemory;
        }

        const owned_name = self.allocator.dupe(u8, name);
        errdefer self.allocator.free(owned_name);

        mod.* = Mod{
            .allocator = self.allocator,
            .name = owned_name,
            .manager = self,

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

        self.mods.append(self.allocator, mod);
    }

    pub fn loadModStage(self: *ModManager, func_name: []const u8) !void {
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

fn loadAssetCallback(env: ?*anyopaque, mod: *Mod, args: []const Val, rets: []Val) ?*c.wasm_trap_t {
    _ = env;
    _ = rets;

    const path = mod.raw(mod.readSlice(args[0].ptr, args[1].ptr) catch null orelse {
        const msg = "load_asset: invalid path pointer or length";
        return c.wasmtime_trap_new(msg.ptr, msg.len);
    });

    const data = mod.raw(mod.readSlice(args[2].ptr, args[3].ptr) catch null orelse {
        const msg = "load_asset: invalid data pointer or length";
        return c.wasmtime_trap_new(msg.ptr, msg.len);
    });

    std.log.info("Loaded asset '{s}' ({d} bytes)\n", .{path, data.len});

    const trimmedPath = std.mem.trimStart(u8, path, "/\\");

    const basePath = std.Io.Dir.path.resolveAllocPosix(main.stackAllocator.allocator, &.{ "serverAssets", mod.name }) catch unreachable;
    defer main.stackAllocator.free(basePath);

    const joinedPath = std.Io.Dir.path.resolveAllocPosix(main.stackAllocator.allocator, &.{basePath, trimmedPath}) catch unreachable;
    defer main.stackAllocator.free(joinedPath);

    if (!std.mem.startsWith(u8, joinedPath, basePath)) {
        const msg = "load_asset: invalid path";
        return c.wasmtime_trap_new(msg.ptr, msg.len);
    }

    if (!std.Io.Dir.path.isSep(joinedPath[0]) and !std.Io.Dir.path.isSep(joinedPath[basePath.len])) {
        const msg = "load_asset: invalid path";
        return c.wasmtime_trap_new(msg.ptr, msg.len);
    }

    var splitter = std.mem.splitBackwardsScalar(u8, joinedPath, '/');
    _ = splitter.first();

    main.files.cubyzDir().makePath(splitter.rest()) catch |err |{
        const msg = main.stackAllocator.print("load_asset: failed to create file path: {s}", .{@errorName(err)});
        defer main.stackAllocator.free(msg);
        return c.wasmtime_trap_new(msg.ptr, msg.len);
    };

    main.files.cubyzDir().write(joinedPath, data) catch |err |{
        const msg = main.stackAllocator.print("load_asset: failed to write to file: {s}", .{@errorName(err)});
        defer main.stackAllocator.free(msg);
        return c.wasmtime_trap_new(msg.ptr, msg.len);
    };

    return null;
}

fn registerCommandCallback(env: ?*anyopaque, mod: *Mod, args: []const Val, rets: []Val) ?*c.wasm_trap_t {
    _ = env;
    _ = rets;

    const name = mod.raw(mod.readSlice(args[0].ptr, args[1].ptr) catch null orelse {
        const msg = "register_command: invalid name pointer or length";
        return c.wasmtime_trap_new(msg.ptr, msg.len);
    });
    const desc = mod.raw(mod.readSlice(args[2].ptr, args[3].ptr) catch null orelse {
        const msg = "register_command: invalid desc pointer or length";
        return c.wasmtime_trap_new(msg.ptr, msg.len);
    });
    const usage = mod.raw(mod.readSlice(args[4].ptr, args[5].ptr) catch null orelse {
        const msg = "register_command: invalid usage pointer or length";
        return c.wasmtime_trap_new(msg.ptr, msg.len);
    });
    const perm = mod.raw(mod.readSlice(args[6].ptr, args[7].ptr) catch null orelse {
        const msg = "register_command: invalid perm pointer or length";
        return c.wasmtime_trap_new(msg.ptr, msg.len);
    });
    const func = mod.getIndirectFunc(args[8].ptr) orelse {
        const msg = "register_command: invalid callback";
        return c.wasmtime_trap_new(msg.ptr, msg.len);
    };
    main.server.command.registerCommandCallback(name, desc, usage, perm, func, args[9].ptr, mod);
    std.log.info("Registered command: {s}\n", .{name});
    return null;
}

fn sendMessageCallback(env: ?*anyopaque, mod: *Mod, args: []const Val, rets: []Val) ?*c.wasm_trap_t {
    _ = env;
    _ = rets;

    const message = mod.raw(mod.readSlice(args[0].ptr, args[1].ptr) catch null orelse {
        const msg = "load_asset: invalid path pointer or length";
        return c.wasmtime_trap_new(msg.ptr, msg.len);
    });
    main.server.sendMessage("{s}", .{message});
    return null;
}

fn hasCycle(mod: *Mod) bool {
    if (mod.visit_state == .visiting) return true;
    if (mod.visit_state == .done) return false;

    mod.visit_state = .visiting;

    for (mod.dependencies.items) |dep| {
        if (hasCycle(dep)) return true;
    }

    mod.visit_state = .done;
    return false;
}

fn requireModuleCallback(env: ?*anyopaque, mod: *Mod, args: []const Val, rets: []Val) ?*c.wasm_trap_t {
    _ = env;

    const name = mod.raw(mod.readSlice(args[0].ptr, args[1].ptr) catch null orelse {
        const msg = "load_asset: invalid path pointer or length";
        return c.wasmtime_trap_new(msg.ptr, msg.len);
    });
    
    if (mod.manager.findMod(name)) |required| {
        mod.dependencies.append(mod.allocator, required);

        for (mod.manager.mods.items) |entry| {
            entry.visit_state = .unvisited;
        }

        if (hasCycle(mod)) {
            const msg = main.stackAllocator.print(
                "require_module: circular dependency: {s} requires {s}",
                .{ mod.name, required.name },
            );
            defer main.stackAllocator.free(msg);
            return c.wasmtime_trap_new(msg.ptr, msg.len);
        }

        if (!required.current_state_finished) {
            required.children.append(required.allocator, mod);
        }

        rets[0] = .{ .i32 = @intFromBool(required.current_state_finished) };
        return null;
    }

    const msg = main.stackAllocator.print("require_module: requested module {s} does not exist", .{name});
    defer main.stackAllocator.free(msg);
    return c.wasmtime_trap_new(msg.ptr, msg.len);
}

fn getUserNameCallback(env: ?*anyopaque, mod: *Mod, args: []const Val, rets: []Val) ?*c.wasm_trap_t {
    _ = env;

    const user = main.server.getUserByIndex(@intCast(args[0].u32)) orelse {
        const msg = "user_get_name: invalid user index";
        return c.wasmtime_trap_new(msg.ptr, msg.len);
    };
    rets[0] = .{ .u32 = @intCast(user.name.len) };

    const name = mod.readSlice(args[1].ptr, args[2].ptr) catch {
        const msg = "user_get_name: invalid path pointer or length";
        return c.wasmtime_trap_new(msg.ptr, msg.len);
    } orelse {
        return null;
    };

    const copy_len = @min(name.len, user.name.len);

    @memcpy(
        mod.raw(.{ .ptr = name.ptr, .len = copy_len }),
        user.name[0..copy_len],
    );

    return null;
}

fn userGetPositionCallback(env: ?*anyopaque, mod: *Mod, args: []const Val, rets: []Val) ?*c.wasm_trap_t {
    _ = env;
    _ = rets;

    const user = main.server.getUserByIndex(@intCast(args[0].u32)) orelse {
        const msg = "user_get_position: invalid user index";
        return c.wasmtime_trap_new(msg.ptr, msg.len);
    };

    const pos = user.player().pos;
    for (@as([3]f64, pos), [3]usize{1, 2, 3}) |axis, idx| {
        const ptr = mod.check(f64, args[idx].ptr) catch {
            const msg = "user_get_position: invalid position ptr";
            return c.wasmtime_trap_new(msg.ptr, msg.len);
        };
        mod.set(f64, ptr, axis);
    }

    return null;
}

fn userTeleportCallback(env: ?*anyopaque, mod: *Mod, args: []const Val, rets: []Val) ?*c.wasm_trap_t {
    _ = env;
    _ = mod;
    _ = rets;

    const user = main.server.getUserByIndex(@intCast(args[0].u32)) orelse {
        const msg = "user_teleport: invalid user index";
        return c.wasmtime_trap_new(msg.ptr, msg.len);
    };
    for ([3]usize{1, 2, 3}) |idx| {
        if (!std.math.isFinite(args[idx].f64)) {
            const msg = "user_teleport: coordinates must be finite";
            return c.wasmtime_trap_new(msg.ptr, msg.len);
        }
    }

    main.network.protocols.generic_update.sendTPCoordinates(user.conn, .{args[1].f64, args[2].f64, args[3].f64});
    return null;
}

fn userSendMessageCallback(env: ?*anyopaque, mod: *Mod, args: []const Val, rets: []Val) ?*c.wasm_trap_t {
    _ = env;
    _ = rets;

    const user = main.server.getUserByIndex(@intCast(args[0].u32)) orelse {
        const msg = "user_send_message: invalid user index";
        return c.wasmtime_trap_new(msg.ptr, msg.len);
    };

    const message = mod.raw(mod.readSlice(args[1].ptr, args[2].ptr) catch null orelse {
        const msg = "user_send_message: invalid message pointer or length";
        return c.wasmtime_trap_new(msg.ptr, msg.len);
    });
    user.sendRawMessage(message);
    return null;
}

fn serverLogCallback(env: ?*anyopaque, mod: *Mod, args: []const Val, rets: []Val) ?*c.wasm_trap_t {
    _ = env;
    _ = rets;

    const message = mod.raw(mod.readSlice(args[0].ptr, args[1].ptr) catch null orelse {
        const msg = "server_log: invalid message pointer or length";
        return c.wasmtime_trap_new(msg.ptr, msg.len);
    });
    main.log.server("{s}", .{message});
    return null;
}