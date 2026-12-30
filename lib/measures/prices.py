"""Dated price table. An unknown model has no price: it is reported apart."""
import json
import os
import re

TABLE = os.path.join(os.path.dirname(os.path.abspath(__file__)),
                     'prices.json')
DATED = re.compile(r'(-\d{8})?(\[1m\])?$')


def load(path=TABLE):
    with open(path, encoding='utf-8') as h:
        return json.load(h)


def total(price, tokens):
    return sum(p * (n or 0) for p, n in zip(price, tokens)) / 1e6


def pricer(table):
    """price(model, speed, inp, cc5, cc1h, cr, out) -> dollars or None."""
    def price(model, speed, *tokens):
        name = DATED.sub('', model or '')
        if name == '<synthetic>':
            return 0.0
        row = table['models'].get(name)
        if row is None:
            return None
        long = table['long'].get(name)
        if long and sum(n or 0 for n in tokens[:4]) > long['above']:
            row = long['price']
        if speed == 'fast':
            if name not in table['fast']:
                return None
            row = [p * table['fast'][name] for p in row]
        return total(row, tokens)
    return price
