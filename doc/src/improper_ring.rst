.. index:: improper_style ring
.. index:: improper_style ring/kk
.. index:: improper_style ring/omp

improper_style ring command
===========================

Accelerator Variants: *ring/kk*, *ring/omp*

Syntax
""""""

.. code-block:: LAMMPS

   improper_style ring

Examples
""""""""

.. code-block:: LAMMPS

   improper_style ring
   improper_coeff 1 8000 109.5

Description
"""""""""""

The *ring* improper style uses the potential

.. math::

   E = &\frac{1}{6} K \left(\Delta_{ijl} + \Delta_{ijk} + \Delta_{kjl} \right)^6 \\
   \Delta_{ijl} = & \cos{\theta_{ijl} - \cos{\theta_0}} \\
   \Delta_{ijk} = & \cos{\theta_{ijk} - \cos{\theta_0}} \\
   \Delta_{kjl} = & \cos{\theta_{kjl} - \cos{\theta_0}}

where :math:`K` is a prefactor, :math:`\theta` is the angle formed by
the atoms specified by (i,j,k,l) indices and :math:`\theta_0` its
equilibrium value.

If the 4 atoms in an improper quadruplet (listed in the data file read
by the :doc:`read_data <read_data>` command) are ordered i,j,k,l then
:math:`\theta_{ijl}` is the angle between atoms i,j and l,
:math:`\theta_{ijk}` is the angle between atoms i,j and k,
:math:`\theta_{kjl}` is the angle between atoms j,k, and l.

.. versionchanged:: TBD

The angle :math:`\theta` in each of the three terms is the interior
angle at the central atom j, that is, the angle between the two bond
vectors that point from atom j to the two other atoms of that term.
For a tetrahedral center such as a methine carbon :math:`\theta_0` is
therefore about 109.5 degrees.  Earlier versions used the angle between
consecutive bond vectors, for which a tetrahedral center corresponds to
a :math:`\theta_0` of about 70.5 degrees.  Coefficients determined for
that convention must be converted via
:math:`\theta_0 \to 180^\circ - \theta_0`.

The "ring" improper style implements the improper potential introduced
by Destree et al., in Equation (9) of :ref:`(Destree) <Destree>`.  This
potential does not affect small amplitude vibrations but is used in an
ad-hoc way to prevent the onset of accidentally large amplitude
fluctuations leading to the occurrence of a planar conformation of the
three bonds i-j, j-k and j-l, an intermediate conformation toward the
chiral inversion of a methine carbon.  In the "Impropers" section of
data file four atoms: i, j, k and l are specified with i,j and l lying
on the backbone of the chain and k specifying the chirality of j.

The following coefficients must be defined for each improper type via
the :doc:`improper_coeff <improper_coeff>` command as in the example
above, or in the data file or restart files read by the
:doc:`read_data <read_data>` or :doc:`read_restart <read_restart>`
commands:

* :math:`K` (energy)
* :math:`\theta_0` (degrees)

----------

.. include:: accel_styles.rst

----------

Symmetry convention
"""""""""""""""""""

For the *ring* improper style, the second atom in the quadruplet is the
atom of symmetry; all other atoms are considered interchangeable.  This
convention is relevant for operations that require knowledge of how atoms
are ordered, such as automatic assignment of new improper types by
:doc:`fix bond/react <fix_bond_react>`.

Restrictions
""""""""""""

This improper style can only be used if LAMMPS was built with the
EXTRA-MOLECULE package.  See the :doc:`Build package <Build_package>`
doc page for more info.

Related commands
""""""""""""""""

:doc:`improper_coeff <improper_coeff>`

.. _Destree:

**(Destree)** M. Destree, F. Laupretre, A. Lyulin, and J.-P.  Ryckaert,
J Chem Phys, 112, 9632 (2000).
