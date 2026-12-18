# Prism Graphics Core

Prism Graphics Core is a fixed-function 3D triangle renderer written in Verilog. It transforms indexed meshes from object space to screen space, rasterizes the triangles, and writes covered pixels to an external framebuffer. I built it for Computer-Aided VLSI System Design at National Taiwan University. This repository contains the submitted V4 design.

## Architecture

```mermaid
flowchart LR
    V[Vertex memory] --> T[FP32 vertex transform]
    T --> G[Triangle assembly and setup]
    I[Index memory] --> G
    G --> R[Eight rasterization contexts]
    R --> W[Pixel filtering and write queue]
    W --> F[Framebuffer]
```

The core overlaps vertex transformation, triangle assembly, and rasterization. Eight rasterization contexts can work on separate triangles while a single writer commits at most one pixel per cycle. Because every covered pixel receives the same color, the backend can filter redundant writes from overlapping triangles. When the core can establish that the remaining work adds no new pixels, it stops issuing work and drains outstanding operations before asserting `finish`.

## Integration

The `core` module connects to separate vertex, index, and framebuffer memory interfaces. It receives the viewport dimensions, primitive counts, and transformation matrices through its input ports. See [rtl/core.v](rtl/core.v) for the top-level interface.

For simulation, add `rtl/` to the include search path and supply a testbench, compatible memory models, and licensed Synopsys DesignWare models for `DW_fp_add`, `DW_fp_sub`, `DW_fp_mult`, and `DW_fp_div`.

## Results

The submitted design scored **100/100**, passing all seven official patterns in **581,795 cycles** and earning **20/20** performance points. See [RESULTS.md](RESULTS.md) for the cycle count of each pattern and the grading threshold.
