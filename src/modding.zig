const std = @import("std");
const c = @import("c");
const main = @import("main");
const wasm = main.wasm;
const Mod = wasm.Mod;
const Val = wasm.Val;

pub const funcs = [_]wasm.FuncDecl{
	.{.args = &.{.ptr, .ptr, .ptr, .ptr}, .rets = &.{}, .name = "load_asset", .func = loadAssetCallback, .side = .server},
	.{.args = &.{.ptr, .ptr, .ptr, .ptr, .ptr, .ptr, .ptr, .ptr, .ptr, .ptr}, .rets = &.{}, .name = "register_command", .func = registerCommandCallback, .side = .server},
	.{.args = &.{.ptr, .ptr}, .rets = &.{.i32}, .name = "require_module", .func = requireModuleCallback, .side = .server},

	.{.args = &.{.ptr, .ptr}, .rets = &.{}, .name = "send_message", .func = sendMessageCallback, .side = .server},

	.{.args = &.{.u32, .ptr, .ptr}, .rets = &.{.u32}, .name = "user_get_name", .func = getUserNameCallback, .side = .server},
	.{.args = &.{.u32, .ptr, .ptr, .ptr}, .rets = &.{}, .name = "user_get_position", .func = userGetPositionCallback, .side = .server},
	.{.args = &.{.u32, .f64, .f64, .f64}, .rets = &.{}, .name = "user_teleport", .func = userTeleportCallback, .side = .server},
	.{.args = &.{.u32, .ptr, .ptr}, .rets = &.{}, .name = "user_send_message", .func = userSendMessageCallback, .side = .server},

	.{.args = &.{.ptr, .ptr}, .rets = &.{}, .name = "server_log", .func = serverLogCallback, .side = .server},

	.{.args = &.{.ptr, .ptr}, .rets = &.{.u32}, .name = "block_get_block", .func = blockGetBlockCallback, .side = .server},
	.{.args = &.{.i32, .i32, .i32, .u32}, .rets = &.{}, .name = "world_set_block", .func = worldSetBlockCallback, .side = .server},
};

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
    
    if (mod.runtime.findMod(name)) |required| {
        mod.dependencies.append(mod.allocator, required);

        for (mod.runtime.mods.items) |entry| {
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

fn blockGetBlockCallback(env: ?*anyopaque, mod: *Mod, args: []const Val, rets: []Val) ?*c.wasm_trap_t {
    _ = env;

    const id = mod.raw(mod.readSlice(args[0].ptr, args[1].ptr) catch null orelse {
        const msg = "server_log: invalid message pointer or length";
        return c.wasmtime_trap_new(msg.ptr, msg.len);
    });
    const block = main.blocks.getBlockById(id) catch {
        rets[0] = .{ .u32 = std.math.maxInt(u32) };
        return null;
    };
    rets[0] = .{ .u32 = @backingInt(main.blocks.Block{.typ = block, .data = 0}) };
    return null;
}

fn worldSetBlockCallback(env: ?*anyopaque, mod: *Mod, args: []const Val, rets: []Val) ?*c.wasm_trap_t {
    _ = env;
    _ = mod;
    _ = rets;

    const world = main.server.world orelse {
        const msg = "world_set_block: world does not exist";
        return c.wasmtime_trap_new(msg.ptr, msg.len);
    };
    const block: main.blocks.Block = @fromBackingInt(args[3].u32);
    _ = world.updateBlock(args[0].i32, args[1].i32, args[2].i32, block);
    return null;
}