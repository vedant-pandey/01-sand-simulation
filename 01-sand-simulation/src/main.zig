const std = @import("std");
const rl = @import("raylib");

const Vec2 = rl.Vector2;
const Vec3 = rl.Vector3;

fn resizeBuffer(buffer: *std.ArrayList(Cell), allocator: std.mem.Allocator, rows: i32, cols: i32) !void {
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

const Attributes = struct {
    type: CellType,
    dir: Directions,
    color: rl.Color,
};

inline fn getInd(row: isize, col:isize, cols:isize) usize {
    return @intCast(row * cols + col);
}

inline fn isValid(buffer: *const std.ArrayList(Cell), row: isize, col: isize, rows: i32, cols: i32) bool {
    return row >= 0 and col >= 0 and row < rows and col < cols and buffer.items[getInd(row, col, cols)].type == .empty;
}

inline fn validateAndSet(buffer: *std.ArrayList(Cell), row: isize, col: isize, rows: i32, cols: i32, mType: CellType) bool {
    if (!isValid(buffer, row, col, rows, cols)) {
        return false;
    }

    buffer.items[@intCast(row * rows + col)].type = mType;
    return true;
}

const CellType = enum(u8) {
    empty,
    sand,
    smoke,

    pub fn getAttributes(self: @This()) Attributes {
        return switch (self) {
            .empty => .{
                .type = .empty,
                .dir = .{},
                .color = rl.Color.white,
            },
            .sand => .{
                .type = .sand,
                .dir = .{ .down = true, .down_left = true, .down_right = true },
                .color = rl.Color.brown,
            },
            .smoke => .{
                .type = .smoke,
                .dir = .{
                    .up = true,
                    .up_left = true,
                    .up_right = true,
                },
                .color = rl.Color.dark_gray,
            },
        };
    }
};

const Directions = packed struct(u8) {
    up: bool = false,
    up_left: bool = false,
    left: bool = false,
    down_left: bool = false,
    down: bool = false,
    down_right: bool = false,
    right: bool = false,
    up_right: bool = false,
};

const Cell = struct {
    updateFrame: usize = 0,
    type: CellType = .empty,
};

pub fn main() anyerror!void {
    var arena = std.heap.ArenaAllocator.init(std.heap.c_allocator);
    defer arena.deinit();
    const allocator = arena.allocator();

    const screenWidth: i32 = 1511;
    const screenHeight: i32 = 1283;

    // rl.setConfigFlags(.{ .window_resizable = true });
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
    const rows: isize = @divTrunc(screenHeight, cellStepY);
    const cols: isize = @divTrunc(screenWidth, cellStepX);
    var blueBuffer = try std.ArrayList(Cell).initCapacity(allocator, @intCast(rows * cols));
    for (0..(rows * cols)) |_| {
        try blueBuffer.append(allocator, .{});
    }
    defer blueBuffer.deinit(allocator);
    var redBuffer = try blueBuffer.clone(allocator);

    std.debug.print("{} {} {} \n", .{ rows, cols, @sizeOf(Cell) });

    // try resizeBuffer(&buffer, allocator, rows, cols);

    var timeAccumulator: f32 = 0.0;
    const updateRate: f32 = 1.0 / 60.0;

    while (!rl.windowShouldClose()) {
        rl.beginDrawing();
        defer rl.endDrawing();
        rl.clearBackground(.light_gray);

        if (rl.getCurrentMonitor() != curMon) {
            curMon = rl.getCurrentMonitor();
        }

        // if (rl.isWindowResized()) {
        //     screenHeight = rl.getScreenHeight();
        //     screenWidth = rl.getScreenWidth();
        //     rows = @divTrunc(screenHeight, cellStepY);
        //     cols = @divTrunc(screenWidth, cellStepX);
        //
        //     try resizeBuffer(&buffer, allocator, rows, cols);
        // }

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
                    blueBuffer.items[row * rows + col] = .{
                        .type = .sand,
                        .updateFrame = 0,
                    };
                }
                if (rl.isMouseButtonDown(.right) and rl.checkCollisionPointRec(mouseVec, rect)) {
                    blueBuffer.items[row * rows + col] = .{
                        .type = .smoke,
                        .updateFrame = 0,
                    };
                }

                const color: rl.Color = blueBuffer.items[row * rows + col].type.getAttributes().color;
                rl.drawRectangleRec(rect, color);
            }
        }

        timeAccumulator += rl.getFrameTime();

        if (timeAccumulator > updateRate) {
            var row: isize = 0;
            while (row < rows) : (row += 1) {
                var col: isize = 0;
                while (col < cols) : (col += 1) {
                    const mType = blueBuffer.items[@intCast(row * rows + col)].type;
                    const attrib = mType.getAttributes();
                    // up
                    // up left
                    // up right
                    // down
                    // down left
                    // down right
                    // left
                    // right

                    if (attrib.dir.up and validateAndSet(&blueBuffer, row - 1, col, rows, cols, mType)) {
                        // redBuffer.items[@intCast((row - 1) * rows + col)].type = mType;
                        redBuffer.items[@intCast(row * rows + col)].type = .empty;
                    } else if (attrib.dir.up_left and validateAndSet(&blueBuffer, row - 1, col - 1, rows, cols, mType)) {
                        redBuffer.items[@intCast((row) * rows + col)].type = .empty;
                        // redBuffer.items[@intCast((row - 1) * rows + col - 1)].type = mType;
                    } else if (attrib.dir.up_right and validateAndSet(&blueBuffer, row - 1, col + 1, rows, cols, mType)) {
                        redBuffer.items[@intCast((row) * rows + col)].type = .empty;
                        // redBuffer.items[@intCast((row - 1) * rows + col + 1)].type = mType;
                    } else if (attrib.dir.down and validateAndSet(&blueBuffer, row + 1, col, rows, cols, mType)) {
                        redBuffer.items[@intCast((row) * rows + col)].type = .empty;
                        // redBuffer.items[@intCast((row + 1) * rows + col)].type = mType;
                    } else if (attrib.dir.down_left and validateAndSet(&blueBuffer, row + 1, col - 1, rows, cols, mType)) {
                        redBuffer.items[@intCast((row) * rows + col)].type = .empty;
                        // redBuffer.items[@intCast((row + 1) * rows + col - 1)].type = mType;
                    } else if (attrib.dir.down_right and validateAndSet(&blueBuffer, row + 1, col + 1, rows, cols, mType)) {
                        redBuffer.items[@intCast((row) * rows + col)].type = .empty;
                        // redBuffer.items[@intCast((row + 1) * rows + col + 1)].type = mType;
                    } else if (attrib.dir.left and validateAndSet(&blueBuffer, row, col - 1, rows, cols, mType)) {
                        redBuffer.items[@intCast((row) * rows + col)].type = .empty;
                        // redBuffer.items[@intCast((row) * rows + col + 1)].type = mType;
                    } else if (attrib.dir.right and validateAndSet(&blueBuffer, row, col + 1, rows, cols, mType)) {
                        redBuffer.items[@intCast((row) * rows + col)].type = .empty;
                        // redBuffer.items[@intCast((row) * rows + col - 1)].type = mType;
                    }
                }
            }
            timeAccumulator -= updateRate;
            @memcpy(blueBuffer.items, redBuffer.items);
            @memcpy(redBuffer.items, blueBuffer.items);
        }
    }
}
