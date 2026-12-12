---
title: What Task Manager's Performance tab shows (CPU, memory, GPU, disk, network)
tags: performance, task manager, cpu, memory, gpu, disk, network, wi-fi, ethernet, graphs, usage, unified memory, memory pressure, swap, stutter, slow, temperature, clock speed
---
Task Manager (Window ▸ Task Manager, or Option-Command-T) has two tabs: Programs lists the Windows programs Ferry runs, and Performance shows the whole Mac, laid out like Windows Task Manager's Performance page. On the left are CPU, Memory, GPU, Disk and one row per active Wi-Fi or Ethernet connection, each with its current value. Click one to see its graphs of the last 60 seconds (one reading a second, newest at the right) and its figures underneath. When a game started from Ferry begins during those 60 seconds, a line with its name marks the moment, so you can see what it does to the Mac. Readings are only taken while the Performance tab can be seen (not while the window is minimised or hidden).

CPU: % Utilization is how busy the whole processor was, from 0 to 100%. Each core shows a small graph per core instead; on Apple silicon the performance cores and the efficiency cores have their own colour. Also shown: the chip, the number of cores, the processes running on the Mac and the time since the Mac started (days:hours:minutes:seconds).

Memory: the graph's top is all the Mac's memory. In use is app memory, wired memory (macOS's own, which can't be moved) and compressed memory. Cached is file data macOS keeps in memory and gives up the moment something needs the room, so Available is free plus cached. Swap used is memory moved to the disk. Memory pressure is macOS's own measure: green is fine; orange or red means macOS is compressing memory or moving it to disk, and games stutter. Close other apps, or lower the game's texture quality.

Unified memory: on Apple silicon the processor and the graphics chip share one memory. There is no separate video memory, so what the graphics chip uses (a game's textures, for example) counts in Memory too, and the Memory page says how much of it the graphics chip is using.

GPU: separate small graphs for the parts macOS reports, each 0 to 100%: Overall (how much of the time the graphics chip was busy), Renderer (colouring the pixels of each frame) and Tiler (placing each frame's shapes). A part macOS doesn't report on a Mac is left out rather than shown as 0. GPU memory is what the graphics chip has in use, on a scale of what Metal lets it use. A graphics chip at or near 100% while the game stutters means the game asks for more than it can draw: lower the resolution or graphics settings, or turn on MetalFX where Troubleshoot offers it.

Disk: Active time adds up the time the Mac's internal disk spent on requests each second, so several at once can read 100% while the disk still has room. Transfer rate shows reading as a solid line and writing as a dashed one, on a scale that grows with the speed. Capacity and Available are for the startup volume. A game building its shader cache or loading a level reads and writes a lot; that's normal.

Network: Throughput shows receiving as a solid line and sending as a dashed one, in bits a second (Kbps, Mbps, Gbps). Unlike the percentages, the top of this graph changes with the traffic, so a small download and a large one both fill it. Also shown: the connection's name, its device name (en0) and its IPv4 address. After a pause the rows show – until the next reading.

Not shown: temperatures, fan speed, power use (watts) and the processor's live clock speed. macOS only gives those to tools running with administrator rights, and Ferry doesn't ask for them. Apple silicon also changes its clock speed many times a second, so one number would say little.

Everything comes from macOS's own counters, the ones Activity Monitor reads, with no permissions, prompts or extra software. The figures can differ slightly from Activity Monitor's because they are taken at a different moment.
