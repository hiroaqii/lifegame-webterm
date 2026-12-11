const std = @import("std");
const chasen = @import("chasen");

const model = @import("model.zig");

pub const ViewState = struct {
    world: ?model.World,
    paused: bool,
    viewport_x: usize,
    viewport_y: usize,
    zoom: u8,
    speed_index: usize,
    speed_interval_ns: u64,
};

pub fn view(surface: *chasen.Surface, state: ViewState) !void {
    const size = surface.size();
    if (size.width == 0 or size.height == 0) return;

    surface.hideCursor();
    surface.clearAll();

    _ = surface.borrowTextAt(.{ .col = 0, .row = 0 }, "Lifegame Webterm", .{ .bold = true });

    if (state.world) |world| {
        const mode = if (state.paused) "paused" else "running";
        _ = try surface.printAt(
            .{ .col = 0, .row = 1 },
            .{ .fg = .gray },
            "{s}  gen:{d}  pop:{d}  view:{d},{d}  z:{d}  speed:{d}ms L{d}",
            .{
                mode,
                world.generation,
                world.population(),
                state.viewport_x,
                state.viewport_y,
                state.zoom,
                state.speed_interval_ns / std.time.ns_per_ms,
                state.speed_index + 1,
            },
        );

        const grid_rect = gridRect(size) orelse return;
        drawGrid(surface, grid_rect, world.grid, .{
            .x = state.viewport_x,
            .y = state.viewport_y,
            .zoom = state.zoom,
        });
    } else {
        _ = surface.borrowTextAt(
            .{ .col = 0, .row = 3 },
            "model is not initialized",
            .{ .fg = .{ .index = 9 } },
        );
    }

    const footer_row = size.height - 1;
    _ = surface.borrowTextAt(
        .{ .col = 0, .row = footer_row },
        "space: run/pause  n: step  r: randomize  c: clear" ++
            "  h/j/k/l: pan  +/-: zoom  [/]: speed  q: quit",
        .{ .bold = true },
    );
}

const Viewport = struct {
    x: usize,
    y: usize,
    zoom: u8,
};

fn gridRect(size: chasen.Size) ?chasen.Rect {
    if (size.height <= 3 or size.width == 0) return null;
    return .{
        .col = 0,
        .row = 2,
        .width = size.width,
        .height = size.height - 3,
    };
}

fn drawGrid(
    surface: *chasen.Surface,
    rect: chasen.Rect,
    grid: model.Grid,
    viewport: Viewport,
) void {
    const zoom: u16 = @max(viewport.zoom, 1);
    // Terminal cells are usually taller than they are wide visually, so each
    // logical Life cell spans two columns to look closer to square.
    const cell_width = zoom * 2;
    const cell_height = zoom;

    const visible_cols = rect.width / cell_width;
    const visible_rows = rect.height / cell_height;

    var row: u16 = 0;
    while (row < visible_rows) : (row += 1) {
        const grid_y = viewport.y + row;
        if (grid_y >= grid.height) break;

        var col: u16 = 0;
        while (col < visible_cols) : (col += 1) {
            const grid_x = viewport.x + col;
            if (grid_x >= grid.width) break;
            if (grid.get(grid_x, grid_y) == .alive) {
                surface.fillBorrowed(.{
                    .col = rect.col + col * cell_width,
                    .row = rect.row + row * cell_height,
                    .width = cell_width,
                    .height = cell_height,
                }, .{ .char = .{ .grapheme = "#" }, .style = .{ .fg = .{ .index = 10 } } });
            }
        }
    }
}

test "renders status summary" {
    var world = try model.World.init(std.testing.allocator, 5, 5);
    defer world.deinit(std.testing.allocator);
    world.grid.set(2, 2, .alive);

    var ts: chasen.testing.TestSurface = undefined;
    try ts.init(80, 10);
    defer ts.deinit();

    try view(&ts.surface, .{
        .world = world,
        .paused = true,
        .viewport_x = 0,
        .viewport_y = 0,
        .zoom = 1,
        .speed_index = 1,
        .speed_interval_ns = 250 * std.time.ns_per_ms,
    });

    try ts.expectCellText(.{ .col = 0, .row = 0 }, "L");
    try ts.expectCellText(.{ .col = 0, .row = 1 }, "p");
    try ts.expectCellText(.{ .col = 0, .row = 9 }, "s");
}

test "renders visible live cells in viewport" {
    var world = try model.World.init(std.testing.allocator, 6, 6);
    defer world.deinit(std.testing.allocator);
    world.grid.set(2, 3, .alive);

    var ts: chasen.testing.TestSurface = undefined;
    try ts.init(20, 8);
    defer ts.deinit();

    try view(&ts.surface, .{
        .world = world,
        .paused = true,
        .viewport_x = 1,
        .viewport_y = 2,
        .zoom = 2,
        .speed_index = 1,
        .speed_interval_ns = 250 * std.time.ns_per_ms,
    });

    try ts.expectCellText(.{ .col = 4, .row = 4 }, "#");
    try ts.expectCellText(.{ .col = 7, .row = 5 }, "#");
    try ts.expectCellText(.{ .col = 8, .row = 5 }, " ");
    try ts.expectCellText(.{ .col = 4, .row = 6 }, " ");
}
