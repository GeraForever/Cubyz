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
	.{.args = &.{.u32, .ptr}, .rets = &.{}, .name = "user_get_position", .func = userGetPositionCallback, .side = .server},
	.{.args = &.{.u32, .f64, .f64, .f64}, .rets = &.{}, .name = "user_teleport", .func = userTeleportCallback, .side = .server},
	.{.args = &.{.u32, .ptr, .ptr}, .rets = &.{}, .name = "user_send_message", .func = userSendMessageCallback, .side = .server},

	.{.args = &.{.ptr, .ptr}, .rets = &.{}, .name = "server_log", .func = serverLogCallback, .side = .server},

	.{.args = &.{.ptr, .ptr}, .rets = &.{.u32}, .name = "block_get_block", .func = blockGetBlockCallback, .side = .server},
	.{.args = &.{.i32, .i32, .i32, .u32}, .rets = &.{}, .name = "world_set_block", .func = worldSetBlockCallback, .side = .server},

	.{.args = &.{.u32}, .rets = &.{}, .name = "component_deinit", .func = componentDeinitCallback, .side = .client},
	.{.args = &.{.u32, .ptr}, .rets = &.{}, .name = "component_get_pos", .func = componentGetPosCallback, .side = .client},
	.{.args = &.{.u32, .ptr}, .rets = &.{}, .name = "component_get_size", .func = componentGetSizeCallback, .side = .client},

	.{.args = &.{.ptr, .ptr, .ptr, .ptr, .ptr, .ptr}, .rets = &.{.u32}, .name = "register_window", .func = registerWindowCallback, .side = .client},
	.{.args = &.{}, .rets = &.{}, .name = "update_window_positions", .func = updateWindowPositionsCallback, .side = .client},

	.{.args = &.{.u32, .u32}, .rets = &.{}, .name = "window_set_root", .func = windowSetRootCallback, .side = .client},
	.{.args = &.{.u32, .ptr}, .rets = &.{}, .name = "window_get_root", .func = windowGetRootCallback, .side = .client},

	.{.args = &.{.u32, .u32}, .rets = &.{}, .name = "window_set_title_bar", .func = windowSetTitleBarCallback, .side = .client},
	.{.args = &.{.u32, .ptr}, .rets = &.{}, .name = "window_get_title_bar", .func = windowGetTitleBarCallback, .side = .client},

	.{.args = &.{.u32, .ptr}, .rets = &.{}, .name = "window_set_pos", .func = windowSetPosCallback, .side = .client},
	.{.args = &.{.u32, .ptr}, .rets = &.{}, .name = "window_get_pos", .func = windowGetPosCallback, .side = .client},

	.{.args = &.{.u32, .ptr}, .rets = &.{}, .name = "window_set_size", .func = windowSetSizeCallback, .side = .client},
	.{.args = &.{.u32, .ptr}, .rets = &.{}, .name = "window_get_size", .func = windowGetSizeCallback, .side = .client},

	.{.args = &.{.u32, .ptr}, .rets = &.{}, .name = "window_set_content_size", .func = windowSetContentSizeCallback, .side = .client},
	.{.args = &.{.u32, .ptr}, .rets = &.{}, .name = "window_get_content_size", .func = windowGetContentSizeCallback, .side = .client},

	.{.args = &.{.u32, .f32}, .rets = &.{}, .name = "window_set_scale", .func = windowSetScaleCallback, .side = .client},
	.{.args = &.{.u32}, .rets = &.{.f32}, .name = "window_get_scale", .func = windowGetScaleCallback, .side = .client},

	.{.args = &.{.u32, .f32}, .rets = &.{}, .name = "window_set_spacing", .func = windowSetSpacingCallback, .side = .client},
	.{.args = &.{.u32}, .rets = &.{.f32}, .name = "window_get_spacing", .func = windowGetSpacingCallback, .side = .client},

	.{.args = &.{.u32, .ptr, .ptr}, .rets = &.{}, .name = "window_set_id", .func = windowSetIdCallback, .side = .client},
	.{.args = &.{.u32, .ptr, .ptr}, .rets = &.{.u32}, .name = "window_get_id", .func = windowGetIdCallback, .side = .client},

	.{.args = &.{.u32, .ptr}, .rets = &.{}, .name = "window_set_data", .func = windowSetDataCallback, .side = .client},
	.{.args = &.{.u32}, .rets = &.{.ptr}, .name = "window_get_data", .func = windowGetDataCallback, .side = .client},

	.{.args = &.{.u32, .i32}, .rets = &.{}, .name = "window_set_show_title_bar", .func = windowSetShowTitleBarCallback, .side = .client},
	.{.args = &.{.u32}, .rets = &.{.i32}, .name = "window_get_show_title_bar", .func = windowGetShowTitleBarCallback, .side = .client},

	.{.args = &.{.u32, .i32}, .rets = &.{}, .name = "window_set_has_background", .func = windowSetHasBackgroundCallback, .side = .client},
	.{.args = &.{.u32}, .rets = &.{.i32}, .name = "window_get_has_background", .func = windowGetHasBackgroundCallback, .side = .client},

	.{.args = &.{.u32, .i32}, .rets = &.{}, .name = "window_set_hide_if_mouse_grabbed", .func = windowSetHideIfMouseGrabbedCallback, .side = .client},
	.{.args = &.{.u32}, .rets = &.{.i32}, .name = "window_get_hide_if_mouse_grabbed", .func = windowGetHideIfMouseGrabbedCallback, .side = .client},

	.{.args = &.{.u32, .i32}, .rets = &.{}, .name = "window_set_close_if_mouse_grabbed", .func = windowSetCloseIfMouseGrabbedCallback, .side = .client},
	.{.args = &.{.u32}, .rets = &.{.i32}, .name = "window_get_close_if_mouse_grabbed", .func = windowGetCloseIfMouseGrabbedCallback, .side = .client},

	.{.args = &.{.u32, .i32}, .rets = &.{}, .name = "window_set_closeable", .func = windowSetCloseableCallback, .side = .client},
	.{.args = &.{.u32}, .rets = &.{.i32}, .name = "window_get_closeable", .func = windowGetCloseableCallback, .side = .client},

	.{.args = &.{.u32, .i32}, .rets = &.{}, .name = "window_set_is_hud", .func = windowSetIsHudCallback, .side = .client},
	.{.args = &.{.u32}, .rets = &.{.i32}, .name = "window_get_is_hud", .func = windowGetIsHudCallback, .side = .client},

	.{.args = &.{.u32, .u32, .u32, .u32, .f32, .u32, .u32}, .rets = &.{}, .name = "window_set_relative_position", .func = windowSetRelativePositionCallback, .side = .client},
	.{.args = &.{.u32, .u32, .ptr, .ptr, .ptr, .ptr, .ptr}, .rets = &.{}, .name = "window_get_relative_position", .func = windowGetRelativePositionCallback, .side = .client},

	.{.args = &.{.ptr, .f32, .ptr, .ptr, .u32}, .rets = &.{.u32}, .name = "label_init", .func = labelInitCallback, .side = .client},
	.{.args = &.{.u32, .ptr, .ptr}, .rets = &.{}, .name = "label_update_text", .func = labelUpdateTextCallback, .side = .client},

	.{.args = &.{.ptr, .f32, .ptr, .ptr, .ptr, .ptr, .u32, .u32, .f32}, .rets = &.{.u32}, .name = "button_init", .func = buttonInitCallback, .side = .client},
	.{.args = &.{.u32}, .rets = &.{.u32}, .name = "button_inner_label", .func = buttonInnerLabelCallback, .side = .client},

	.{.args = &.{.ptr, .f32, .ptr, .ptr, .u32, .ptr, .ptr}, .rets = &.{.u32}, .name = "checkbox_init", .func = checkboxInitCallback, .side = .client},

	.{.args = &.{.ptr, .f32, .f32}, .rets = &.{.u32}, .name = "vertical_list_init", .func = verticalListInitCallback, .side = .client},
	.{.args = &.{.u32, .u32}, .rets = &.{}, .name = "vertical_list_add", .func = verticalListAddCallback, .side = .client},
	.{.args = &.{.u32, .ptr, .u32}, .rets = &.{}, .name = "vertical_list_set", .func = verticalListSetCallback, .side = .client},
	.{.args = &.{.u32, .ptr}, .rets = &.{.u32}, .name = "vertical_list_get", .func = verticalListGetCallback, .side = .client},
	.{.args = &.{.u32, .u32}, .rets = &.{}, .name = "vertical_list_finish", .func = verticalListFinishCallback, .side = .client},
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

	const basePath = std.Io.Dir.path.resolveAllocPosix(main.stackAllocator.allocator, &.{"serverAssets", mod.name}) catch unreachable;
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

	main.files.cubyzDir().makePath(splitter.rest()) catch |err| {
		const msg = main.stackAllocator.print("load_asset: failed to create file path: {s}", .{@errorName(err)});
		defer main.stackAllocator.free(msg);
		return c.wasmtime_trap_new(msg.ptr, msg.len);
	};

	main.files.cubyzDir().write(joinedPath, data) catch |err| {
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
				.{mod.name, required.name},
			);
			defer main.stackAllocator.free(msg);
			return c.wasmtime_trap_new(msg.ptr, msg.len);
		}

		if (!required.current_state_finished) {
			required.children.append(required.allocator, mod);
		}

		rets[0] = .{.i32 = @intFromBool(required.current_state_finished)};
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
	rets[0] = .{.u32 = @intCast(user.name.len)};

	const name = mod.readSlice(args[1].ptr, args[2].ptr) catch {
		const msg = "user_get_name: invalid path pointer or length";
		return c.wasmtime_trap_new(msg.ptr, msg.len);
	} orelse {
		return null;
	};

	const copy_len = @min(name.len, user.name.len);

	@memcpy(
		mod.raw(.{.ptr = name.ptr, .len = copy_len}),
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

	const ptr = mod.check([3]f64, args[1].ptr) catch {
		const msg = "user_get_position: invalid position ptr";
		return c.wasmtime_trap_new(msg.ptr, msg.len);
	};
	mod.set([3]f64, ptr, user.player().pos);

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
		rets[0] = .{.u32 = std.math.maxInt(u32)};
		return null;
	};
	rets[0] = .{.u32 = @backingInt(main.blocks.Block{.typ = block, .data = 0})};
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
	_ = world.updateBlock(args[0].i32, args[1].i32, args[2].i32, block, .{});
	return null;
}

fn componentDeinitCallback(env: ?*anyopaque, mod: *Mod, args: []const Val, rets: []Val) ?*c.wasm_trap_t {
	_ = env;
	_ = mod;
	_ = rets;

	const component = main.gui.getComponent(@fromBackingInt(args[0].u32)) orelse {
		const msg = "component_deinit: invalid component id";
		return c.wasmtime_trap_new(msg.ptr, msg.len);
	};

	component.deinit();

	return null;
}

fn componentGetPosCallback(env: ?*anyopaque, mod: *Mod, args: []const Val, rets: []Val) ?*c.wasm_trap_t {
	_ = env;
	_ = rets;

	const component = main.gui.getComponent(@fromBackingInt(args[0].u32)) orelse {
		const msg = "component_get_pos: invalid component id";
		return c.wasmtime_trap_new(msg.ptr, msg.len);
	};

	const ptr = mod.check([2]f32, args[1].ptr) catch return invalidPointer("component_get_pos");

	mod.set([2]f32, ptr, component.size());

	return null;
}

fn componentGetSizeCallback(env: ?*anyopaque, mod: *Mod, args: []const Val, rets: []Val) ?*c.wasm_trap_t {
	_ = env;
	_ = rets;

	const component = main.gui.getComponent(@fromBackingInt(args[0].u32)) orelse {
		const msg = "component_get_size: invalid component id";
		return c.wasmtime_trap_new(msg.ptr, msg.len);
	};

	const ptr = mod.check([2]f32, args[1].ptr) catch return invalidPointer("component_get_size");

	mod.set([2]f32, ptr, component.pos());

	return null;
}

fn invalidWindow(name: []const u8) ?*c.wasm_trap_t {
	const msg = main.stackAllocator.print("{s}: invalid window id", .{name});
	defer main.stackAllocator.free(msg);
	return c.wasmtime_trap_new(msg.ptr, msg.len);
}

fn invalidPointer(name: []const u8) ?*c.wasm_trap_t {
	const msg = main.stackAllocator.print("{s}: invalid pointer", .{name});
	defer main.stackAllocator.free(msg);
	return c.wasmtime_trap_new(msg.ptr, msg.len);
}

fn registerWindowCallback(env: ?*anyopaque, mod: *Mod, args: []const Val, rets: []Val) ?*c.wasm_trap_t {
	_ = env;

	const onOpenFn = mod.getIndirectFunc(args[0].ptr) orelse {
		const msg = "register_window: invalid callback";
		return c.wasmtime_trap_new(msg.ptr, msg.len);
	};
	const onCloseFn = mod.getIndirectFunc(args[2].ptr) orelse {
		const msg = "register_window: invalid callback";
		return c.wasmtime_trap_new(msg.ptr, msg.len);
	};

	const allocation = mod.readSlice(args[4].ptr, args[5].ptr) catch null orelse return invalidPointer("register_window");

	const window = main.worldArena.create(main.gui.GuiWindow);
	window.* = main.gui.GuiWindow{.contentSize = .{0, 0}, .id = main.worldArena.dupe(u8, mod.raw(allocation))};

	window.onOpenFn = .{.wasm = .{.exec = onOpenFn, .data = args[1].ptr, .mod = mod}};
	window.onCloseFn = .{.wasm = .{.exec = onCloseFn, .data = args[3].ptr, .mod = mod}};

	main.gui.addWindow(window) catch {
		const msg = "register_window: duplicate window";
		return c.wasmtime_trap_new(msg.ptr, msg.len);
	};

	rets[0] = .{.u32 = window.index};
	return null;
}

fn updateWindowPositionsCallback(env: ?*anyopaque, mod: *Mod, args: []const Val, rets: []Val) ?*c.wasm_trap_t {
	_ = env;
	_ = mod;
	_ = args;
	_ = rets;

	main.gui.updateWindowPositions();

	return null;
}

fn windowSetPosCallback(env: ?*anyopaque, mod: *Mod, args: []const Val, rets: []Val) ?*c.wasm_trap_t {
	_ = env;
	_ = rets;

	const win = main.gui.getWindow(args[0].u32) orelse return invalidWindow("window_set_pos");
	const ptr = mod.check([2]f32, args[1].ptr) catch return invalidPointer("window_set_pos");

	const pos = mod.memory()[ptr.ptr .. ptr.ptr + ptr.len];
	win.pos = .{
		std.mem.bytesToValue(f32, pos[0..4]),
		std.mem.bytesToValue(f32, pos[4..8]),
	};

	return null;
}

fn windowGetPosCallback(env: ?*anyopaque, mod: *Mod, args: []const Val, rets: []Val) ?*c.wasm_trap_t {
	_ = env;
	_ = rets;

	const win = main.gui.getWindow(args[0].u32) orelse return invalidWindow("window_get_pos");
	const ptr = mod.check([2]f32, args[1].ptr) catch return invalidPointer("window_get_pos");

	mod.set([2]f32, ptr, win.pos);
	return null;
}
fn windowSetSizeCallback(env: ?*anyopaque, mod: *Mod, args: []const Val, rets: []Val) ?*c.wasm_trap_t {
	_ = env;
	_ = rets;

	const win = main.gui.getWindow(args[0].u32) orelse return invalidWindow("window_set_size");
	const ptr = mod.check([2]f32, args[1].ptr) catch return invalidPointer("window_set_size");

	const bytes = mod.raw(ptr);
	win.size = .{
		std.mem.bytesToValue(f32, bytes[0..4]),
		std.mem.bytesToValue(f32, bytes[4..8]),
	};
	return null;
}

fn windowGetSizeCallback(env: ?*anyopaque, mod: *Mod, args: []const Val, rets: []Val) ?*c.wasm_trap_t {
	_ = env;
	_ = rets;

	const win = main.gui.getWindow(args[0].u32) orelse return invalidWindow("window_get_size");
	const ptr = mod.check([2]f32, args[1].ptr) catch return invalidPointer("window_get_size");

	mod.set([2]f32, ptr, win.size);
	return null;
}

fn windowSetContentSizeCallback(env: ?*anyopaque, mod: *Mod, args: []const Val, rets: []Val) ?*c.wasm_trap_t {
	_ = env;
	_ = rets;

	const win = main.gui.getWindow(args[0].u32) orelse return invalidWindow("window_set_content_size");
	const ptr = mod.check([2]f32, args[1].ptr) catch return invalidPointer("window_set_content_size");

	const bytes = mod.raw(ptr);
	win.contentSize = .{
		std.mem.bytesToValue(f32, bytes[0..4]),
		std.mem.bytesToValue(f32, bytes[4..8]),
	};
	return null;
}

fn windowGetContentSizeCallback(env: ?*anyopaque, mod: *Mod, args: []const Val, rets: []Val) ?*c.wasm_trap_t {
	_ = env;
	_ = rets;

	const win = main.gui.getWindow(args[0].u32) orelse return invalidWindow("window_get_content_size");
	const ptr = mod.check([2]f32, args[1].ptr) catch return invalidPointer("window_get_content_size");

	mod.set([2]f32, ptr, win.contentSize);
	return null;
}

fn windowSetScaleCallback(env: ?*anyopaque, mod: *Mod, args: []const Val, rets: []Val) ?*c.wasm_trap_t {
	_ = env;
	_ = mod;
	_ = rets;

	const win = main.gui.getWindow(args[0].u32) orelse return invalidWindow("window_set_scale");
	win.scale = args[1].f32;
	return null;
}

fn windowGetScaleCallback(env: ?*anyopaque, mod: *Mod, args: []const Val, rets: []Val) ?*c.wasm_trap_t {
	_ = env;
	_ = mod;

	const win = main.gui.getWindow(args[0].u32) orelse return invalidWindow("window_get_scale");
	rets[0] = .{.f32 = win.scale};
	return null;
}

fn windowSetSpacingCallback(env: ?*anyopaque, mod: *Mod, args: []const Val, rets: []Val) ?*c.wasm_trap_t {
	_ = env;
	_ = mod;
	_ = rets;

	const win = main.gui.getWindow(args[0].u32) orelse return invalidWindow("window_set_spacing");
	win.spacing = args[1].f32;
	return null;
}

fn windowGetSpacingCallback(env: ?*anyopaque, mod: *Mod, args: []const Val, rets: []Val) ?*c.wasm_trap_t {
	_ = env;
	_ = mod;

	const win = main.gui.getWindow(args[0].u32) orelse return invalidWindow("window_set_spacing");
	rets[0] = .{.f32 = win.spacing};
	return null;
}

fn windowSetShowTitleBarCallback(env: ?*anyopaque, mod: *Mod, args: []const Val, rets: []Val) ?*c.wasm_trap_t {
	_ = env;
	_ = mod;
	_ = rets;

	const win = main.gui.getWindow(args[0].u32) orelse return invalidWindow("window_set_show_title_bar");
	win.showTitleBar = args[1].i32 != 0;
	return null;
}

fn windowGetShowTitleBarCallback(env: ?*anyopaque, mod: *Mod, args: []const Val, rets: []Val) ?*c.wasm_trap_t {
	_ = env;
	_ = mod;

	const win = main.gui.getWindow(args[0].u32) orelse return invalidWindow("window_get_show_title_bar");
	rets[0] = .{.i32 = @intFromBool(win.showTitleBar)};
	return null;
}

fn windowSetRootCallback(env: ?*anyopaque, mod: *Mod, args: []const Val, rets: []Val) ?*c.wasm_trap_t {
	_ = env;
	_ = mod;
	_ = rets;

	const win = main.gui.getWindow(args[0].u32) orelse return invalidWindow("window_set_root");
	win.rootComponent = if (args[1].u32 != 0) main.gui.getComponent(@fromBackingInt(args[1].u32)) orelse {
		const msg = "window_set_root: invalid component";
		return c.wasmtime_trap_new(msg.ptr, msg.len);
	} else null;
	return null;
}

fn windowGetRootCallback(env: ?*anyopaque, mod: *Mod, args: []const Val, rets: []Val) ?*c.wasm_trap_t {
	_ = env;
	_ = rets;

	const win = main.gui.getWindow(args[0].u32) orelse return invalidWindow("window_get_root");
	const ptr = mod.check(u32, args[1].ptr) catch return invalidPointer("window_get_root");

	if (win.rootComponent) |component| {
		mod.set(u32, ptr, @backingInt(component.index()));
	} else {
		mod.set(u32, ptr, 0);
	}
	return null;
}

fn windowSetTitleBarCallback(env: ?*anyopaque, mod: *Mod, args: []const Val, rets: []Val) ?*c.wasm_trap_t {
	_ = env;
	_ = mod;
	_ = rets;

	const win = main.gui.getWindow(args[0].u32) orelse return invalidWindow("window_set_title_bar");
	const component = if (args[1].u32 != 0) main.gui.getComponent(@fromBackingInt(args[1].u32)) orelse {
		const msg = "window_set_title_bar: invalid component";
		return c.wasmtime_trap_new(msg.ptr, msg.len);
	} else null;
	if (component != null and component.? != .horizontalList) {
		const msg = "window_set_title_bar: invalid component, must be a horizontal list";
		return c.wasmtime_trap_new(msg.ptr, msg.len);
	}
	win.titleBar = if (component) |comp| comp.horizontalList else null;
	return null;
}

fn windowGetTitleBarCallback(env: ?*anyopaque, mod: *Mod, args: []const Val, rets: []Val) ?*c.wasm_trap_t {
	_ = env;
	_ = rets;

	const win = main.gui.getWindow(args[0].u32) orelse return invalidWindow("window_get_title_bar");
	const ptr = mod.check(u32, args[1].ptr) catch return invalidPointer("window_get_title_bar");

	if (win.titleBar) |titlebar| {
		mod.set(u32, ptr, @backingInt(titlebar.index));
	} else {
		mod.set(u32, ptr, 0);
	}
	return null;
}

fn windowSetIdCallback(env: ?*anyopaque, mod: *Mod, args: []const Val, rets: []Val) ?*c.wasm_trap_t {
	_ = env;
	_ = rets;

	const win = main.gui.getWindow(args[0].u32) orelse return invalidWindow("window_set_id");
	const allocation = mod.readSlice(args[1].ptr, args[2].ptr) catch null orelse return invalidPointer("window_set_id");

	const bytes = mod.raw(allocation);

	win.id = main.worldArena.dupe(u8, bytes);

	return null;
}

fn windowGetIdCallback(env: ?*anyopaque, mod: *Mod, args: []const Val, rets: []Val) ?*c.wasm_trap_t {
	_ = env;

	const win = main.gui.getWindow(args[0].u32) orelse return invalidWindow("window_get_id");
	const capacity: usize = args[2].u32;

	rets[0] = .{.u32 = @intCast(win.id.len)};

	if (capacity == 0) return null;

	const allocation = mod.readSlice(args[1].ptr, capacity) catch null orelse return invalidPointer("window_get_id");

	const destination = mod.raw(allocation);
	const copy_len = @min(destination.len, win.id.len);
	@memcpy(destination[0..copy_len], win.id[0..copy_len]);

	return null;
}

fn windowSetDataCallback(env: ?*anyopaque, mod: *Mod, args: []const Val, rets: []Val) ?*c.wasm_trap_t {
	_ = env;
	_ = mod;
	_ = rets;

	const win = main.gui.getWindow(args[0].u32) orelse return invalidWindow("window_set_id");

	win.data = args[1].ptr;

	return null;
}

fn windowGetDataCallback(env: ?*anyopaque, mod: *Mod, args: []const Val, rets: []Val) ?*c.wasm_trap_t {
	_ = env;
	_ = mod;

	const win = main.gui.getWindow(args[0].u32) orelse return invalidWindow("window_get_id");

	rets[0] = .{.ptr = @intCast(win.data)};

	return null;
}

fn windowSetHasBackgroundCallback(env: ?*anyopaque, mod: *Mod, args: []const Val, rets: []Val) ?*c.wasm_trap_t {
	_ = env;
	_ = mod;
	_ = rets;

	const win = main.gui.getWindow(args[0].u32) orelse return invalidWindow("window_set_has_background");
	win.hasBackground = args[1].i32 != 0;
	return null;
}

fn windowGetHasBackgroundCallback(env: ?*anyopaque, mod: *Mod, args: []const Val, rets: []Val) ?*c.wasm_trap_t {
	_ = env;
	_ = mod;

	const win = main.gui.getWindow(args[0].u32) orelse return invalidWindow("window_get_has_background");
	rets[0] = .{.i32 = @intFromBool(win.hasBackground)};
	return null;
}

fn windowSetHideIfMouseGrabbedCallback(env: ?*anyopaque, mod: *Mod, args: []const Val, rets: []Val) ?*c.wasm_trap_t {
	_ = env;
	_ = mod;
	_ = rets;

	const win = main.gui.getWindow(args[0].u32) orelse return invalidWindow("window_set_hide_if_mouse_grabbed");
	win.hideIfMouseIsGrabbed = args[1].i32 != 0;
	return null;
}

fn windowGetHideIfMouseGrabbedCallback(env: ?*anyopaque, mod: *Mod, args: []const Val, rets: []Val) ?*c.wasm_trap_t {
	_ = env;
	_ = mod;

	const win = main.gui.getWindow(args[0].u32) orelse return invalidWindow("window_get_hide_if_mouse_grabbed");
	rets[0] = .{.i32 = @intFromBool(win.hideIfMouseIsGrabbed)};
	return null;
}

fn windowSetCloseIfMouseGrabbedCallback(env: ?*anyopaque, mod: *Mod, args: []const Val, rets: []Val) ?*c.wasm_trap_t {
	_ = env;
	_ = mod;
	_ = rets;

	const win = main.gui.getWindow(args[0].u32) orelse return invalidWindow("window_set_close_if_mouse_grabbed");
	win.closeIfMouseIsGrabbed = args[1].i32 != 0;
	return null;
}

fn windowGetCloseIfMouseGrabbedCallback(env: ?*anyopaque, mod: *Mod, args: []const Val, rets: []Val) ?*c.wasm_trap_t {
	_ = env;
	_ = mod;

	const win = main.gui.getWindow(args[0].u32) orelse return invalidWindow("window_get_close_if_mouse_grabbed");
	rets[0] = .{.i32 = @intFromBool(win.closeIfMouseIsGrabbed)};
	return null;
}

fn windowSetCloseableCallback(env: ?*anyopaque, mod: *Mod, args: []const Val, rets: []Val) ?*c.wasm_trap_t {
	_ = env;
	_ = mod;
	_ = rets;

	const win = main.gui.getWindow(args[0].u32) orelse return invalidWindow("window_set_closeable");
	win.closeable = args[1].i32 != 0;
	return null;
}

fn windowGetCloseableCallback(env: ?*anyopaque, mod: *Mod, args: []const Val, rets: []Val) ?*c.wasm_trap_t {
	_ = env;
	_ = mod;

	const win = main.gui.getWindow(args[0].u32) orelse return invalidWindow("window_get_closeable");
	rets[0] = .{.i32 = @intFromBool(win.closeable)};
	return null;
}

fn windowSetIsHudCallback(env: ?*anyopaque, mod: *Mod, args: []const Val, rets: []Val) ?*c.wasm_trap_t {
	_ = env;
	_ = mod;
	_ = rets;

	const win = main.gui.getWindow(args[0].u32) orelse return invalidWindow("window_set_is_hud");
	win.isHud = args[1].i32 != 0;
	return null;
}

fn windowGetIsHudCallback(env: ?*anyopaque, mod: *Mod, args: []const Val, rets: []Val) ?*c.wasm_trap_t {
	_ = env;
	_ = mod;

	const win = main.gui.getWindow(args[0].u32) orelse return invalidWindow("window_get_is_hud");
	rets[0] = .{.i32 = @intFromBool(win.isHud)};
	return null;
}

fn windowSetRelativePositionCallback(env: ?*anyopaque, mod: *Mod, args: []const Val, rets: []Val) ?*c.wasm_trap_t {
	_ = env;
	_ = mod;
	_ = rets;

	const win = main.gui.getWindow(args[0].u32) orelse return invalidWindow("window_set_relative_position");

	const axis = args[1].u32;
	if (axis >= 2) {
		const msg = "window_set_relative_position: axis must be 0 or 1";
		return c.wasmtime_trap_new(msg.ptr, msg.len);
	}

	const tag = args[2].u32;
	const reference = args[3].u32;
	const ratio = args[4].f32;
	const self_attachment = args[5].u32;
	const other_attachment = args[6].u32;

	win.relativePosition[axis] = switch (tag) {
		0 => .{.ratio = ratio},
		1 => .{.attachedToFrame = .{
			.selfAttachmentPoint = @fromBackingInt(@intCast(self_attachment)),
			.otherAttachmentPoint = @fromBackingInt(@intCast(other_attachment)),
		}},
		2 => .{.relativeToWindow = .{
			.reference = main.gui.getWindow(reference) orelse return invalidWindow("window_set_relative_position"),
			.ratio = ratio,
		}},
		3 => .{.attachedToWindow = .{
			.reference = main.gui.getWindow(reference) orelse return invalidWindow("window_set_relative_position"),
			.selfAttachmentPoint = @fromBackingInt(@intCast(self_attachment)),
			.otherAttachmentPoint = @fromBackingInt(@intCast(other_attachment)),
		}},
		else => {
			const msg = "window_set_relative_position: invalid position tag";
			return c.wasmtime_trap_new(msg.ptr, msg.len);
		},
	};

	return null;
}

fn windowGetRelativePositionCallback(env: ?*anyopaque, mod: *Mod, args: []const Val, rets: []Val) ?*c.wasm_trap_t {
	_ = env;
	_ = rets;

	const win = main.gui.getWindow(args[0].u32) orelse return invalidWindow("window_get_relative_position");

	const axis = args[1].u32;
	if (axis >= 2) {
		const msg = "window_get_relative_position: axis must be 0 or 1";
		return c.wasmtime_trap_new(msg.ptr, msg.len);
	}

	const tag_ptr = mod.check(u32, args[2].ptr) catch return invalidPointer("window_get_relative_position");
	const reference_ptr = mod.check(u32, args[3].ptr) catch return invalidPointer("window_get_relative_position");
	const ratio_ptr = mod.check(f32, args[4].ptr) catch return invalidPointer("window_get_relative_position");
	const self_attachment_ptr = mod.check(u32, args[5].ptr) catch return invalidPointer("window_get_relative_position");
	const other_attachment_ptr = mod.check(u32, args[6].ptr) catch return invalidPointer("window_get_relative_position");

	var tag: u32 = 0;
	var reference: u32 = 0;
	var ratio: f32 = 0;
	var self_attachment: u32 = 0;
	var other_attachment: u32 = 0;

	switch (win.relativePosition[axis]) {
		.ratio => |value| {
			tag = 0;
			ratio = value;
		},
		.attachedToFrame => |value| {
			tag = 1;
			self_attachment = @backingInt(value.selfAttachmentPoint);
			other_attachment = @backingInt(value.otherAttachmentPoint);
		},
		.relativeToWindow => |value| {
			tag = 2;
			reference = value.reference.index;
			ratio = value.ratio;
		},
		.attachedToWindow => |value| {
			tag = 3;
			reference = value.reference.index;
			self_attachment = @backingInt(value.selfAttachmentPoint);
			other_attachment = @backingInt(value.otherAttachmentPoint);
		},
	}

	mod.set(u32, tag_ptr, tag);
	mod.set(u32, reference_ptr, reference);
	mod.set(f32, ratio_ptr, ratio);
	mod.set(u32, self_attachment_ptr, self_attachment);
	mod.set(u32, other_attachment_ptr, other_attachment);

	return null;
}

fn labelInitCallback(env: ?*anyopaque, mod: *Mod, args: []const Val, rets: []Val) ?*c.wasm_trap_t {
	_ = env;

	const ptr = mod.check([2]f32, args[0].ptr) catch return invalidPointer("label_init");

	const pos_mem = mod.memory()[ptr.ptr .. ptr.ptr + ptr.len];
	const pos: main.vec.Vec2f = .{
		std.mem.bytesToValue(f32, pos_mem[0..4]),
		std.mem.bytesToValue(f32, pos_mem[4..8]),
	};

	const maxWidth = args[1].f32;

	const allocation = mod.readSlice(args[2].ptr, args[3].ptr) catch null orelse return invalidPointer("label_init");

	const text = mod.raw(allocation);

	const alignment: main.graphics.TextBuffer.Alignment = switch (args[4].u32) {
		0 => .left,
		1 => .center,
		2 => .right,
		else => {
			const msg = "label_init: invalid alignment";
			return c.wasmtime_trap_new(msg.ptr, msg.len);
		},
	};

	const label = main.gui.GuiComponent.Label.init(pos, maxWidth, text, alignment);
	rets[0] = .{.u32 = @backingInt(label.index)};
	return null;
}

fn labelUpdateTextCallback(env: ?*anyopaque, mod: *Mod, args: []const Val, rets: []Val) ?*c.wasm_trap_t {
	_ = env;
	_ = rets;

	const component = main.gui.getComponent(@fromBackingInt(args[0].u32)) orelse {
		const msg = "label_update_text: invalid component";
		return c.wasmtime_trap_new(msg.ptr, msg.len);
	};
	if (component != .label) {
		const msg = "label_update_text: invalid component, must be a label";
		return c.wasmtime_trap_new(msg.ptr, msg.len);
	}

	const allocation = mod.readSlice(args[1].ptr, args[2].ptr) catch null orelse return invalidPointer("label_update_text");

	const text = mod.raw(allocation);
	component.label.updateText(text);

	return null;
}

fn buttonInitCallback(env: ?*anyopaque, mod: *Mod, args: []const Val, rets: []Val) ?*c.wasm_trap_t {
	_ = env;

	const ptr = mod.check([2]f32, args[0].ptr) catch return invalidPointer("button_init");

	const pos_mem = mod.memory()[ptr.ptr .. ptr.ptr + ptr.len];
	const pos: main.vec.Vec2f = .{
		std.mem.bytesToValue(f32, pos_mem[0..4]),
		std.mem.bytesToValue(f32, pos_mem[4..8]),
	};

	const maxWidth = args[1].f32;

	const allocation = mod.readSlice(args[2].ptr, args[3].ptr) catch null orelse return invalidPointer("button_init");

	const text = mod.raw(allocation);

	const callback = mod.getIndirectFunc(args[4].ptr) orelse {
		const msg = "button_init: invalid callback";
		return c.wasmtime_trap_new(msg.ptr, msg.len);
	};

	const data = args[5].ptr;

	const disabled = args[6].u32 != 0;
	const hideBackground = args[7].u32 != 0;
	const border = args[8].f32;

	const button = main.gui.GuiComponent.Button.initText(pos, maxWidth, text, .{
		.onAction = .{.wasm = .{
			.inner = callback,
			.data = data,
			.mod = mod,
		}},
		.disabled = disabled,
		.hideBackground = hideBackground,
		.border = border,
	});
	rets[0] = .{.u32 = @backingInt(button.index)};
	return null;
}

fn buttonInnerLabelCallback(env: ?*anyopaque, mod: *Mod, args: []const Val, rets: []Val) ?*c.wasm_trap_t {
	_ = env;
	_ = mod;

	const component = main.gui.getComponent(@fromBackingInt(args[0].u32)) orelse {
		const msg = "button_inner_label: invalid component";
		return c.wasmtime_trap_new(msg.ptr, msg.len);
	};
	if (component != .button) {
		const msg = "button_inner_label: invalid component, must be a button";
		return c.wasmtime_trap_new(msg.ptr, msg.len);
	}

	if (component.button.child != .label) {
		const msg = "button_inner_label: invalid child component, must be a label";
		return c.wasmtime_trap_new(msg.ptr, msg.len);
	}

	rets[0] = .{.u32 = @backingInt(component.button.child.index())};

	return null;
}

fn checkboxInitCallback(env: ?*anyopaque, mod: *Mod, args: []const Val, rets: []Val) ?*c.wasm_trap_t {
	_ = env;

	const ptr = mod.check([2]f32, args[0].ptr) catch return invalidPointer("checkbox_init");

	const pos_mem = mod.memory()[ptr.ptr .. ptr.ptr + ptr.len];
	const pos: main.vec.Vec2f = .{
		std.mem.bytesToValue(f32, pos_mem[0..4]),
		std.mem.bytesToValue(f32, pos_mem[4..8]),
	};

	const width = args[1].f32;

	const allocation = mod.readSlice(args[2].ptr, args[3].ptr) catch null orelse return invalidPointer("checkbox_init");

	const text = mod.raw(allocation);

	const initialValue = args[4].u32 != 0;

	const callback = mod.getIndirectFunc(args[5].ptr) orelse {
		const msg = "checkbox_init: invalid callback";
		return c.wasmtime_trap_new(msg.ptr, msg.len);
	};

	const data = args[6].ptr;

	const checkbox = main.gui.GuiComponent.CheckBox.initWasm(
		pos,
		width,
		text,
		initialValue,
		.{.wasm = .{
			.exec = callback,
			.data = data,
			.mod = mod,
		}},
	);
	rets[0] = .{.u32 = @backingInt(checkbox.index)};
	return null;
}

fn verticalListInitCallback(env: ?*anyopaque, mod: *Mod, args: []const Val, rets: []Val) ?*c.wasm_trap_t {
	_ = env;

	const ptr = mod.check([2]f32, args[0].ptr) catch return invalidPointer("vertical_list_init");

	const pos_mem = mod.memory()[ptr.ptr .. ptr.ptr + ptr.len];
	const pos: main.vec.Vec2f = .{
		std.mem.bytesToValue(f32, pos_mem[0..4]),
		std.mem.bytesToValue(f32, pos_mem[4..8]),
	};

	const maxHeight = args[1].f32;
	const padding = args[2].f32;

	const list = main.gui.GuiComponent.VerticalList.init(pos, maxHeight, padding);
	rets[0] = .{.u32 = @backingInt(list.index)};
	return null;
}

fn verticalListAddCallback(env: ?*anyopaque, mod: *Mod, args: []const Val, rets: []Val) ?*c.wasm_trap_t {
	_ = env;
	_ = mod;
	_ = rets;

	const component = main.gui.getComponent(@fromBackingInt(args[0].u32)) orelse {
		const msg = "vertical_list_add: invalid component";
		return c.wasmtime_trap_new(msg.ptr, msg.len);
	};
	if (component != .verticalList) {
		const msg = "vertical_list_add: invalid component, must be a vertical_list";
		return c.wasmtime_trap_new(msg.ptr, msg.len);
	}

	const child = main.gui.getComponent(@fromBackingInt(args[1].u32)) orelse {
		const msg = "vertical_list_add: invalid component";
		return c.wasmtime_trap_new(msg.ptr, msg.len);
	};
	component.verticalList.add(child);

	return null;
}

fn verticalListSetCallback(env: ?*anyopaque, mod: *Mod, args: []const Val, rets: []Val) ?*c.wasm_trap_t {
	_ = env;
	_ = mod;
	_ = rets;

	const component = main.gui.getComponent(@fromBackingInt(args[0].u32)) orelse {
		const msg = "vertical_list_set: invalid component";
		return c.wasmtime_trap_new(msg.ptr, msg.len);
	};
	if (component != .verticalList) {
		const msg = "vertical_list_set: invalid component, must be a vertical_list";
		return c.wasmtime_trap_new(msg.ptr, msg.len);
	}

	const index = args[1].ptr;

	if (index >= component.verticalList.children.items.len) {
		const msg = "vertical_list_set: invalid list index";
		return c.wasmtime_trap_new(msg.ptr, msg.len);
	}

	const child = main.gui.getComponent(@fromBackingInt(args[2].u32)) orelse {
		const msg = "vertical_list_set: invalid component";
		return c.wasmtime_trap_new(msg.ptr, msg.len);
	};
	component.verticalList.children.items[@intCast(index)] = child;

	return null;
}

fn verticalListGetCallback(env: ?*anyopaque, mod: *Mod, args: []const Val, rets: []Val) ?*c.wasm_trap_t {
	_ = env;
	_ = mod;

	const component = main.gui.getComponent(@fromBackingInt(args[0].u32)) orelse {
		const msg = "vertical_list_get: invalid component";
		return c.wasmtime_trap_new(msg.ptr, msg.len);
	};
	if (component != .verticalList) {
		const msg = "vertical_list_get: invalid component, must be a vertical_list";
		return c.wasmtime_trap_new(msg.ptr, msg.len);
	}

	const index = args[1].ptr;

	if (index >= component.verticalList.children.items.len) {
		const msg = "vertical_list_set: invalid list index";
		return c.wasmtime_trap_new(msg.ptr, msg.len);
	}

	rets[0] = .{.u32 = @backingInt(component.verticalList.children.items[@intCast(index)])};
	return null;
}

fn verticalListFinishCallback(env: ?*anyopaque, mod: *Mod, args: []const Val, rets: []Val) ?*c.wasm_trap_t {
	_ = env;
	_ = mod;
	_ = rets;

	const component = main.gui.getComponent(@fromBackingInt(args[0].u32)) orelse {
		const msg = "vertical_list_finish: invalid component";
		return c.wasmtime_trap_new(msg.ptr, msg.len);
	};
	if (component != .verticalList) {
		const msg = "vertical_list_finish: invalid component, must be a vertical_list";
		return c.wasmtime_trap_new(msg.ptr, msg.len);
	}

	const alignment: main.graphics.TextBuffer.Alignment = switch (args[1].u32) {
		0 => .left,
		1 => .center,
		2 => .right,
		else => {
			const msg = "vertical_list_finish: invalid alignment";
			return c.wasmtime_trap_new(msg.ptr, msg.len);
		},
	};

	component.verticalList.finish(alignment);

	return null;
}
