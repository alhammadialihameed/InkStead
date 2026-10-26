// SPDX-License-Identifier: GPL-3.0-or-later

import { common } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { mdns } from '@kit.NetworkKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { LanAdapter } from 'libinkstead_ohos.so';
import { LAN_SERVICE_TYPE, TxtEntry, txtEntries, txtRecord, utf8Bytes, utf8Text } from './LanModel';

/** Where resolved and lost services go: the core's lanServiceFound and lanServiceLost. */
export interface LanSink {
  found: (serviceName: string, host: string, port: number, txt: Record<string, string>) => void;
  lost: (serviceName: string) => void;
}

function errText(e: Object): string {
  if (e instanceof Error) {
    return e.message;
  }
  return JSON.stringify(e);
}

/**
 * The LAN adapter for the core (SYN-09) on `@ohos.net.mdns`: advertises this device as
 * `_inkstead._tcp` on the port the core listens on, browses for the same type, resolves what it
 * finds to an address and port, and hands that to the core. The core does everything else (who
 * the service belongs to, Noise over TCP, the sync itself). Every call is caught and logged:
 * discovery failing only means no LAN sync, never a broken screen.
 */
export class MdnsLanAdapter implements LanAdapter {
  private context: common.Context;
  private sink: LanSink;
  private advertised: mdns.LocalServiceInfo | undefined = undefined;
  private discovery: mdns.DiscoveryService | undefined = undefined;

  constructor(context: common.Context, sink: LanSink) {
    this.context = context;
    this.sink = sink;
  }

  startAdvertising(serviceName: string, port: number, txt: Record<string, string>): void {
    this.stopAdvertising();
    const info: mdns.LocalServiceInfo = {
      serviceType: LAN_SERVICE_TYPE,
      serviceName: serviceName,
      port: Number(port),
      serviceAttribute: txtEntries(txt).map((e: TxtEntry): mdns.ServiceAttribute => {
        return { key: e.key, value: utf8Bytes(e.value) };
      })
    };
    this.advertised = info;
    try {
      mdns.addLocalService(this.context, info).then(() => {
        hilog.info(0x0000, 'Inkstead', 'lan: advertising on port %{public}d', info.port ?? 0);
      }).catch((err: BusinessError) => {
        hilog.warn(0x0000, 'Inkstead', 'lan: addLocalService failed: %{public}d', err.code);
      });
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'lan: addLocalService unavailable: %{public}s', errText(e));
    }
  }

  stopAdvertising(): void {
    const info = this.advertised;
    if (info === undefined) {
      return;
    }
    this.advertised = undefined;
    try {
      mdns.removeLocalService(this.context, info).catch((err: BusinessError) => {
        hilog.warn(0x0000, 'Inkstead', 'lan: removeLocalService failed: %{public}d', err.code);
      });
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'lan: removeLocalService unavailable: %{public}s', errText(e));
    }
  }

  startBrowsing(): void {
    if (this.discovery !== undefined) {
      return;
    }
    try {
      const discovery = mdns.createDiscoveryService(this.context, LAN_SERVICE_TYPE);
      discovery.on('serviceFound', (info: mdns.LocalServiceInfo) => this.resolve(info));
      discovery.on('serviceLost', (info: mdns.LocalServiceInfo) => {
        if (info.serviceName.length > 0 && !this.isOwn(info.serviceName)) {
          this.sink.lost(info.serviceName);
        }
      });
      discovery.startSearchingMDNS();
      this.discovery = discovery;
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'lan: discovery unavailable: %{public}s', errText(e));
    }
  }

  stopBrowsing(): void {
    const discovery = this.discovery;
    if (discovery === undefined) {
      return;
    }
    this.discovery = undefined;
    try {
      discovery.stopSearchingMDNS();
      discovery.off('serviceFound');
      discovery.off('serviceLost');
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'lan: stopping discovery failed: %{public}s', errText(e));
    }
  }

  /** Stops both; for a library that is being replaced. */
  shutdown(): void {
    this.stopBrowsing();
    this.stopAdvertising();
  }

  private isOwn(serviceName: string): boolean {
    return this.advertised !== undefined && this.advertised.serviceName === serviceName;
  }

  private resolve(found: mdns.LocalServiceInfo): void {
    if (found.serviceName.length === 0 || this.isOwn(found.serviceName)) {
      return;
    }
    try {
      mdns.resolveLocalService(this.context, found).then((info: mdns.LocalServiceInfo) => {
        const host = info.host?.address ?? '';
        const port = info.port ?? 0;
        if (host.length === 0 || port <= 0 || this.discovery === undefined) {
          return;
        }
        const entries: TxtEntry[] = [];
        const attributes: mdns.ServiceAttribute[] = info.serviceAttribute ?? [];
        for (const a of attributes) {
          entries.push(new TxtEntry(a.key, utf8Text(a.value)));
        }
        this.sink.found(info.serviceName, host, port, txtRecord(entries));
      }).catch((err: BusinessError) => {
        hilog.info(0x0000, 'Inkstead', 'lan: resolve failed: %{public}d', err.code);
      });
    } catch (e) {
      hilog.warn(0x0000, 'Inkstead', 'lan: resolve unavailable: %{public}s', errText(e));
    }
  }
}
