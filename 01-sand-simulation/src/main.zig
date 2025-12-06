const std = @import("std");
const rl = @import("raylib");

const Vec2 = rl.Vector2;
const Vec3 = rl.Vector3;

fn resizeBuffer(blueBuffer: *std.ArrayList(Cell), redBuffer: *std.ArrayList(Cell), allocator: std.mem.Allocator, rows: isize, cols: isize) !void {
    std.debug.print("Resizing buffer from {} to {}\n", .{ blueBuffer.items.len, rows * cols });
    blueBuffer.clearRetainingCapacity();
    try blueBuffer.resize(allocator, @intCast(rows * cols));
    @memset(blueBuffer.items, .{});

    redBuffer.clearRetainingCapacity();
    try redBuffer.resize(allocator, @intCast(rows * cols));
    @memset(redBuffer.items, .{});

    std.debug.print("Buffer resized {}\n", .{blueBuffer.items.len});
}

const Attributes = struct {
    type: CellType = .empty,
    dir: Directions = .{},
    color: rl.Color = .white,
};

inline fn getInd(row: isize, col: isize, cols: isize) usize {
    return @intCast(row * cols + col);
}

inline fn isValid(buffer: *const std.ArrayList(Cell), row: isize, col: isize, rows: isize, cols: isize) bool {
    return row >= 0 and col >= 0 and row < rows and col < cols and buffer.items[getInd(row, col, cols)].attributes.type == .empty;
}

inline fn tryMove(buffer: *std.ArrayList(Cell), row: isize, col: isize, rows: i32, cols: i32, mType: CellType) bool {
    if (!isValid(buffer, row, col, rows, cols)) {
        return false;
    }

    buffer.items[getInd(row, col, cols)].type = mType;
    return true;
}

inline fn moveCell(blueBuffer: *const std.ArrayList(Cell), redBuffer: *const std.ArrayList(Cell), row: isize, col: isize, rows: isize, cols: isize, attrib: Attributes) void {
    var moved = false;

    if (attrib.dir.up and isValid(blueBuffer, row - 1, col, rows, cols)) {
        redBuffer.items[getInd(row - 1, col, cols)].updateAttrib(attrib.type);
        moved = true;
    } else if (attrib.dir.up_left and isValid(blueBuffer, row - 1, col - 1, rows, cols)) {
        redBuffer.items[getInd(row - 1, col - 1, cols)].updateAttrib(attrib.type);
        moved = true;
    } else if (attrib.dir.up_right and isValid(blueBuffer, row - 1, col + 1, rows, cols)) {
        redBuffer.items[getInd(row - 1, col + 1, cols)].updateAttrib(attrib.type);
        moved = true;
    } else if (attrib.dir.down and isValid(blueBuffer, row + 1, col, rows, cols)) {
        redBuffer.items[getInd(row + 1, col, cols)].updateAttrib(attrib.type);
        moved = true;
    } else if (attrib.dir.down_left and isValid(blueBuffer, row + 1, col - 1, rows, cols)) {
        redBuffer.items[getInd(row + 1, col - 1, cols)].updateAttrib(attrib.type);
        moved = true;
    } else if (attrib.dir.down_right and isValid(blueBuffer, row + 1, col + 1, rows, cols)) {
        redBuffer.items[getInd(row + 1, col + 1, cols)].updateAttrib(attrib.type);
        moved = true;
    } else if (attrib.dir.left and isValid(blueBuffer, row, col - 1, rows, cols)) {
        redBuffer.items[getInd(row, col - 1, cols)].updateAttrib(attrib.type);
        moved = true;
    } else if (attrib.dir.right and isValid(blueBuffer, row, col + 1, rows, cols)) {
        redBuffer.items[getInd(row, col + 1, cols)].updateAttrib(attrib.type);
        moved = true;
    }
    if (moved) {
        redBuffer.items[getInd(row, col, cols)].updateAttrib(.empty);
    }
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
    attributes: Attributes = .{},

    pub fn updateAttrib(self: *@This(), cellType: CellType) void {
        self.attributes = switch (cellType) {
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

    // var curMon: i32 = 0;
    var rows: isize = @divTrunc(screenHeight, cellStepY);
    var cols: isize = @divTrunc(screenWidth, cellStepX);
    var blueBuffer = try std.ArrayList(Cell).initCapacity(allocator, @intCast(rows * cols));
    for (0..@intCast(rows * cols)) |_| {
        try blueBuffer.append(allocator, .{});
    }
    defer blueBuffer.deinit(allocator);
    var redBuffer = try blueBuffer.clone(allocator);
    defer redBuffer.deinit(allocator);

    std.debug.print("{} {} {} \n", .{ rows, cols, @sizeOf(Cell) });

    try resizeBuffer(&blueBuffer, &redBuffer, allocator, rows, cols);

    var timeAccumulator: f32 = 0.0;
    const updateRate: f32 = 1.0 / 60.0;

    while (!rl.windowShouldClose()) {
        rl.beginDrawing();
        defer rl.endDrawing();
        rl.clearBackground(.light_gray);
        rl.drawFPS(10, 10);

        // if (rl.getCurrentMonitor() != curMon) {
        //     curMon = rl.getCurrentMonitor();
        // }

        if (rl.isWindowResized()) {
            screenHeight = rl.getScreenHeight();
            screenWidth = rl.getScreenWidth();
            rows = @divTrunc(screenHeight, cellStepY);
            cols = @divTrunc(screenWidth, cellStepX);

            try resizeBuffer(&blueBuffer, &redBuffer, allocator, rows, cols);
        }

        const mouseVec = rl.getMousePosition();
        std.debug.print("{} {}\n", .{mouseVec.x, mouseVec.y});

        var row: isize = 0;
        while (row < rows) : (row += 1) {
            var col: isize = 0;
            while (col < cols) : (col += 1) {
                const rect = rl.Rectangle{
                    .x = @as(f32, @floatFromInt(col * cellStepX)),
                    .y = @as(f32, @floatFromInt(row * cellStepY)),
                    .width = gridWidth,
                    .height = gridHeight,
                };

                if (rl.isMouseButtonDown(.left) and rl.checkCollisionPointRec(mouseVec, rect)) {
                    blueBuffer.items[getInd(row, col, cols)] = .{
                        .updateFrame = 0,
                        .attributes = CellType.getAttributes(.sand),
                    };
                }
                if (rl.isMouseButtonDown(.right) and rl.checkCollisionPointRec(mouseVec, rect)) {
                    blueBuffer.items[getInd(row, col, cols)] = .{
                        .updateFrame = 0,
                        .attributes = CellType.getAttributes(.smoke),
                    };
                }

                const ind = getInd(row, col, cols);
                const color: rl.Color = blueBuffer.items[ind].attributes.color;
                rl.drawRectangleRec(rect, color);
                // const mType = blueBuffer.items[getInd(row, col, cols)].type;
                // if (row == 0 and col == 0 and mType == .smoke) {
                //     redBuffer.items[getInd(row, col, cols)];
                // }
            }
        }

        timeAccumulator += rl.getFrameTime();

        if (timeAccumulator > updateRate) {
            @memcpy(redBuffer.items, blueBuffer.items);
            row = 0;
            while (row < rows) : (row += 1) {
                var col: isize = 0;
                while (col < cols) : (col += 1) {
                    const attrib = blueBuffer.items[getInd(row, col, cols)].attributes;
                    // up
                    // up left
                    // up right
                    // down
                    // down left
                    // down right
                    // left
                    // right
                    // var moved = false;
                    //
                    // if (attrib.dir.up and isValid(&blueBuffer, row - 1, col, rows, cols)) {
                    //     redBuffer.items[getInd(row - 1, col, cols)].updateAttrib(mType);
                    //     moved = true;
                    // } else if (attrib.dir.up_left and isValid(&blueBuffer, row - 1, col - 1, rows, cols)) {
                    //     redBuffer.items[getInd(row - 1, col - 1, cols)].updateAttrib(mType);
                    //     moved = true;
                    // } else if (attrib.dir.up_right and isValid(&blueBuffer, row - 1, col + 1, rows, cols)) {
                    //     redBuffer.items[getInd(row - 1, col + 1, cols)].updateAttrib(mType);
                    //     moved = true;
                    // } else if (attrib.dir.down and isValid(&blueBuffer, row + 1, col, rows, cols)) {
                    //     redBuffer.items[getInd(row + 1, col, cols)].updateAttrib(mType);
                    //     moved = true;
                    // } else if (attrib.dir.down_left and isValid(&blueBuffer, row + 1, col - 1, rows, cols)) {
                    //     redBuffer.items[getInd(row + 1, col - 1, cols)].updateAttrib(mType);
                    //     moved = true;
                    // } else if (attrib.dir.down_right and isValid(&blueBuffer, row + 1, col + 1, rows, cols)) {
                    //     redBuffer.items[getInd(row + 1, col + 1, cols)].updateAttrib(mType);
                    //     moved = true;
                    // } else if (attrib.dir.left and isValid(&blueBuffer, row, col - 1, rows, cols)) {
                    //     redBuffer.items[getInd(row, col - 1, cols)].updateAttrib(mType);
                    //     moved = true;
                    // } else if (attrib.dir.right and isValid(&blueBuffer, row, col + 1, rows, cols)) {
                    //     redBuffer.items[getInd(row, col + 1, cols)].updateAttrib(mType);
                    //     moved = true;
                    // }
                    // if (moved) {
                    //     redBuffer.items[getInd(row, col, cols)].updateAttrib(.empty);
                    // }

                    moveCell(&blueBuffer, &redBuffer, row, col, rows, cols, attrib);
                }
            }
            timeAccumulator -= updateRate;
            @memcpy(blueBuffer.items, redBuffer.items);
            @memcpy(redBuffer.items, blueBuffer.items);
        }
    }
}
