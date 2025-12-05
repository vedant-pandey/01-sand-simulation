const std = @import("std");
const rl = @import("raylib");

const Vec2 = rl.Vector2;
const Vec3 = rl.Vector3;

fn resizeBuffer(buffer: *std.ArrayList(std.ArrayList(Cell)), allocator: std.mem.Allocator, rows: i32, cols: i32) !void {
    std.debug.print("Resizing buffer\n", .{});
    for (buffer.items) |*row| {
        row.deinit(allocator);
    }
    buffer.clearRetainingCapacity();
    try buffer.resize(allocator, @intCast(rows));
    for (buffer.items) |*row| {
        row.* = try std.ArrayList(Cell).initCapacity(allocator, @intCast(cols));
        for (0..row.capacity) |_| {
            try row.append(allocator, .{});
        }
    }
    std.debug.print("Buffer resized\n", .{});
}

const CellType = enum {
    empty,
    sand,
    smoke,

    // pub fn getColor(self: CellType) rl.Color {
    //     switch (self) {
    //         .empty => .white,
    //     }
    // }
};

const Cell = struct {
    updateFrame: usize = 0,
    type: CellType = .empty,
};

pub fn main() anyerror!void {
    var arena = std.heap.ArenaAllocator.init(std.heap.c_allocator);
    defer arena.deinit();
    const allocator = arena.allocator();

    var screenWidth: i32 = 1511;
    var screenHeight: i32 = 1283;

    rl.setConfigFlags(.{ .window_resizable = true });
    rl.initWindow(screenWidth, screenHeight, "raylib-zig [core] example - basic window");
    defer rl.closeWindow();

    rl.setTargetFPS(60);
    rl.setWindowPosition(-393, -1311);
    rl.setExitKey(.q);

    const gridWidth = 10;
    const gridHeight = 10;
    const gridSpacingX = 1;
    const gridSpacingY = 1;

    const cellStepX = gridWidth + gridSpacingX;
    const cellStepY = gridHeight + gridSpacingY;

    var curMon: i32 = 0;
    var rows: i32 = @divTrunc(screenHeight, cellStepY);
    var cols: i32 = @divTrunc(screenWidth, cellStepX);
    var buffer = try std.ArrayList(std.ArrayList(Cell)).initCapacity(allocator, @intCast(rows));
    defer {
        for (buffer.items) |*row| {
            row.deinit(allocator);
        }
        buffer.deinit(allocator);
    }

    try resizeBuffer(&buffer, allocator, rows, cols);

    var timeAccumulator: f32 = 0.0;
    const updateRate: f32 = 1.0 / 60.0;
    var frameCounter: usize = 0;

    while (!rl.windowShouldClose()) {
        rl.beginDrawing();
        defer rl.endDrawing();
        rl.clearBackground(.light_gray);

        if (rl.getCurrentMonitor() != curMon) {
            curMon = rl.getCurrentMonitor();
        }

        if (rl.isWindowResized()) {
            screenHeight = rl.getScreenHeight();
            screenWidth = rl.getScreenWidth();
            rows = @divTrunc(screenHeight, cellStepY);
            cols = @divTrunc(screenWidth, cellStepX);

            try resizeBuffer(&buffer, allocator, rows, cols);
        }

        const mouseVec = rl.getMousePosition();

        for (0..@intCast(rows)) |row| {
            for (0..@intCast(cols)) |col| {
                const rect = rl.Rectangle{
                    .x = @as(f32, @floatFromInt(col * cellStepX)),
                    .y = @as(f32, @floatFromInt(row * cellStepY)),
                    .width = gridWidth,
                    .height = gridHeight,
                };

                if (rl.isMouseButtonDown(.left) and rl.checkCollisionPointRec(mouseVec, rect)) {
                    buffer.items[row].items[col] = .{
                        .type = .sand,
                        .updateFrame = 0,
                    };
                }
                if (rl.isMouseButtonDown(.right) and rl.checkCollisionPointRec(mouseVec, rect)) {
                    buffer.items[row].items[col] = .{
                        .type = .smoke,
                        .updateFrame = 0,
                    };
                }

                const color: rl.Color = switch (buffer.items[row].items[col].type) {
                    .empty => .white,
                    .sand => .brown,
                    .smoke => .gray,
                };
                rl.drawRectangleRec(rect, color);
            }
        }

        timeAccumulator += rl.getFrameTime();

        if (timeAccumulator > updateRate) {
            for (0..@intCast(rows)) |row| {
                for (0..@intCast(cols)) |col| {
                    if (buffer.items[row].items[col].updateFrame != frameCounter) {
                        switch (buffer.items[row].items[col].type) {
                            .sand => {
                                if (row != rows - 1 and buffer.items[row + 1].items[col].type == .empty) {
                                    buffer.items[row].items[col].type = .empty;
                                    buffer.items[row + 1].items[col].type = .sand;
                                    buffer.items[row + 1].items[col].updateFrame = frameCounter;
                                } else if (row != rows - 1 and col != 0 and buffer.items[row + 1].items[col - 1].type == .empty) {
                                    buffer.items[row].items[col].type = .empty;
                                    buffer.items[row + 1].items[col - 1].type = .sand;
                                    buffer.items[row + 1].items[col - 1].updateFrame = frameCounter;
                                } else if (row != rows - 1 and col != cols - 1 and buffer.items[row + 1].items[col + 1].type == .empty) {
                                    buffer.items[row].items[col].type = .empty;
                                    buffer.items[row + 1].items[col + 1].type = .sand;
                                    buffer.items[row + 1].items[col + 1].updateFrame = frameCounter;
                                }
                            },
                            .smoke => {
                                if (row != 0 and buffer.items[row - 1].items[col].type == .empty) {
                                    buffer.items[row].items[col].type = .empty;
                                    buffer.items[row - 1].items[col].type = .smoke;
                                    buffer.items[row - 1].items[col].updateFrame = frameCounter;
                                } else if (row != 0 and col != 0 and buffer.items[row - 1].items[col - 1].type == .empty) {
                                    buffer.items[row].items[col].type = .empty;
                                    buffer.items[row - 1].items[col - 1].type = .smoke;
                                    buffer.items[row - 1].items[col - 1].updateFrame = frameCounter;
                                } else if (row != 0 and col != cols - 1 and buffer.items[row - 1].items[col + 1].type == .empty) {
                                    buffer.items[row].items[col].type = .empty;
                                    buffer.items[row - 1].items[col + 1].type = .smoke;
                                    buffer.items[row - 1].items[col + 1].updateFrame = frameCounter;
                                }
                            },
                            .empty => {},
                        }
                        buffer.items[row].items[col].updateFrame = frameCounter;
                    }
                }
            }

            timeAccumulator -= updateRate;
            frameCounter += 1;
        }
    }
}
